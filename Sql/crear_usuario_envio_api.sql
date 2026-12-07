/*
  Crea (o actualiza) en iWeb el usuario 'envio_api', con el que iComercio envia a iFinan.Api (JWT).
  Es distinto de 'envio' (iFinan anterior). La clave no figura aca: solo su hash (SHA-512 + salt);
  la API lo pasa a BCrypt en el primer login. Volver a ejecutar restaura el hash y agrega accesos.
  Editar la lista de empresas antes de habilitar sucursales reales.
*/
USE iWeb;
SET NOCOUNT ON; SET XACT_ABORT ON;
DECLARE @empresas TABLE (emp_id smallint);
INSERT INTO @empresas VALUES (99);   -- produccion: agregar (1), (2), (3), (100)

BEGIN TRAN;
IF EXISTS (SELECT 1 FROM dbo.usuarios WHERE usu_usuario = N'envio_api')
    UPDATE dbo.usuarios SET usu_cont = N'OaTJGQ+yh0vCM3GlvU6bM0xILFiNy45MazmOzMhcw59SFgGDz/xfpmaYL7fccQMDIt08CZVMcZVYvC2SOuLEbg==', usu_salteado = N'c6bNsA97', usu_habilitado = 1 WHERE usu_usuario = N'envio_api';
ELSE
    INSERT INTO dbo.usuarios (usu_comercio, usu_usuario, usu_cont, per_id, usu_habilitado, usu_fecha_creacion, usu_usuario_creacion, emp_id, usu_salteado)
    VALUES (0, N'envio_api', N'OaTJGQ+yh0vCM3GlvU6bM0xILFiNy45MazmOzMhcw59SFgGDz/xfpmaYL7fccQMDIt08CZVMcZVYvC2SOuLEbg==', NULL, 1, GETDATE(), NULL, 99, N'c6bNsA97');

DECLARE @usu_id smallint = (SELECT TOP 1 usu_id FROM dbo.usuarios WHERE usu_usuario = N'envio_api');
INSERT INTO dbo.UsuarioAcceso (usu_id, emp_id, com_id)
SELECT @usu_id, e.emp_id, NULL FROM @empresas e
WHERE NOT EXISTS (SELECT 1 FROM dbo.UsuarioAcceso a WHERE a.usu_id = @usu_id AND a.emp_id = e.emp_id);
COMMIT;

SELECT u.usu_id, u.usu_usuario, u.usu_habilitado, a.emp_id FROM dbo.usuarios u
JOIN dbo.UsuarioAcceso a ON a.usu_id = u.usu_id WHERE u.usu_usuario = N'envio_api';
