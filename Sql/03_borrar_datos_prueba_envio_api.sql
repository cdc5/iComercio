/*
  Borra de iFinanPru (empresa 99, comercio 4002) los datos creados al probar el envio de
  iComercio a iFinan.Api el 07/12/2026, y deja los creditos 996 y 997 como estaban.

  Por defecto NO borra nada: hace todo dentro de una transaccion, muestra cuantas filas
  afectaria y la deshace. Para borrar de verdad: @Aplicar = 1.

  No toca el usuario 'envio_api' de iWeb: iComercio lo necesita para enviar.
*/
USE iFinanPru;
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @Aplicar bit = 0;
DECLARE @emp int = 99, @com int = 4002, @desde datetime = '2026-12-07';
DECLARE @r TABLE (paso int IDENTITY, tabla sysname, filas int);

BEGIN TRAN;

-- Cuenta corriente: los enviados por el comercio y los que genero la API
DELETE FROM imputacion_cuenta_corriente
WHERE emp_id = @emp AND com_id = @com AND icc_fecha_registracion >= @desde
  AND (IDRemoto BETWEEN 960000 AND 969999
       OR IDRemoto BETWEEN 990000 AND 990999
       OR icc_id IN (530935,530941,530947,530949,530957,530959,530964,530971,530973,530975,530980));
INSERT @r VALUES ('imputacion_cuenta_corriente', @@ROWCOUNT);

-- Solicitudes de fondos, CAP, FF, pagos, gastos, recibos y depositos
DECLARE @sf TABLE (solfon_id bigint);
INSERT @sf
SELECT solfon_id FROM solicitudes_fondos
WHERE emp_id = @emp AND com_id = @com AND SolicitudFondoIDRemoto BETWEEN 96000 AND 96999;

DELETE FROM autorizaciones WHERE emp_id = @emp AND com_id = @com AND solfon_id IN (SELECT solfon_id FROM @sf);
INSERT @r VALUES ('autorizaciones', @@ROWCOUNT);
DELETE FROM solicitudes_fondos_concepto_gastos_proveedores
WHERE emp_id = @emp AND com_id = @com AND solfon_id IN (SELECT solfon_id FROM @sf);
INSERT @r VALUES ('solicitudes_fondos_concepto_gastos_proveedores', @@ROWCOUNT);
DELETE FROM pagos WHERE EmpresaID = @emp AND ComercioID = @com AND PagoID BETWEEN 96000 AND 96999;
INSERT @r VALUES ('pagos', @@ROWCOUNT);
DELETE FROM CapDetalle WHERE EmpresaID = @emp AND ComercioID = @com AND CapID BETWEEN 96000 AND 96999;
INSERT @r VALUES ('CapDetalle', @@ROWCOUNT);
DELETE FROM Cap WHERE EmpresaID = @emp AND ComercioID = @com AND CapID BETWEEN 96000 AND 96999;
INSERT @r VALUES ('Cap', @@ROWCOUNT);
DELETE FROM FF WHERE EmpresaID = @emp AND ComercioID = @com AND FFID BETWEEN 96000 AND 96999;
INSERT @r VALUES ('FF', @@ROWCOUNT);
DELETE FROM gastos WHERE emp_id = @emp AND com_id = @com AND GastoIDRemoto BETWEEN 96000 AND 96999;
INSERT @r VALUES ('gastos', @@ROWCOUNT);
DELETE FROM Recibo WHERE EmpresaID = @emp AND ComercioID = @com AND ReciboIDRemoto BETWEEN 96000 AND 96999;
INSERT @r VALUES ('Recibo', @@ROWCOUNT);
DELETE FROM transferencias_depositos
WHERE emp_id = @emp AND com_id_com = @com AND trandep_id IN (140789,140790,140791,140792,140793);
INSERT @r VALUES ('transferencias_depositos', @@ROWCOUNT);
DELETE FROM solicitudes_fondos WHERE emp_id = @emp AND com_id = @com AND solfon_id IN (SELECT solfon_id FROM @sf);
INSERT @r VALUES ('solicitudes_fondos', @@ROWCOUNT);

-- Creditos previos (996, 997): se deshace la refinanciacion y el adelanto de prueba
UPDATE Credito SET RefinanciacionID = NULL
WHERE emp_id = @emp AND com_id = @com AND CreditoID IN (996,997) AND RefinanciacionID IN (0,9001,9002);
INSERT @r VALUES ('Credito 996/997 (desvincular refinanciacion)', @@ROWCOUNT);
UPDATE Cuota SET ImportePago = 0, FechaUltimoPago = NULL
WHERE emp_id = @emp AND com_id = @com AND CreditoID = 996 AND CuotaID = 1
  AND EXISTS (SELECT 1 FROM Cobranza WHERE emp_id = @emp AND com_id = @com AND CreditoID = 996
              AND CuotaID = 1 AND PcComer = 'PRUEBA');
INSERT @r VALUES ('Cuota 1 del credito 996 (restaurar)', @@ROWCOUNT);

-- Creditos de prueba, cobranzas y refinanciaciones
DELETE FROM Cobranza
WHERE emp_id = @emp AND com_id = @com
  AND (CreditoID IN (9600,9601,9620) OR (CreditoID = 996 AND PcComer = 'PRUEBA'));
INSERT @r VALUES ('Cobranza', @@ROWCOUNT);
DELETE FROM RefinanciacionCobranza
WHERE emp_id = @emp AND com_id = @com AND RefinanciacionID IN (9001,9002,9620) AND CreditoID IN (996,997,9620);
INSERT @r VALUES ('RefinanciacionCobranza', @@ROWCOUNT);
DELETE FROM RefinanciacionCuota
WHERE emp_id = @emp AND com_id = @com AND RefinanciacionID IN (9001,9002,9620) AND CreditoID IN (996,997,9620);
INSERT @r VALUES ('RefinanciacionCuota', @@ROWCOUNT);
UPDATE Credito SET RefinanciacionID = NULL WHERE emp_id = @emp AND com_id = @com AND CreditoID = 9620;
DELETE FROM Refinanciacion
WHERE emp_id = @emp AND com_id = @com AND RefinanciacionID IN (9001,9002,9620) AND CreditoID IN (996,997,9620);
INSERT @r VALUES ('Refinanciacion', @@ROWCOUNT);
DELETE FROM Cuota WHERE emp_id = @emp AND com_id = @com AND CreditoID IN (9600,9601,9620);
INSERT @r VALUES ('Cuota', @@ROWCOUNT);
DELETE FROM CreditoAnulado WHERE emp_id = @emp AND com_id = @com AND CreditoID = 9601;
INSERT @r VALUES ('CreditoAnulado', @@ROWCOUNT);
DELETE FROM Credito WHERE emp_id = @emp AND com_id = @com AND CreditoID IN (9600,9601,9620);
INSERT @r VALUES ('Credito', @@ROWCOUNT);

-- Control diario, cliente y datos de apoyo
DELETE FROM ControlDiario WHERE EmpresaID = @emp AND ComercioID = @com AND Fecha >= '2020-01-01' AND Fecha < '2020-01-02';
INSERT @r VALUES ('ControlDiario', @@ROWCOUNT);
DELETE FROM Cliente WHERE Documento = 99000001 AND TipoDocumentoID = 'DNI' AND Apellido = 'ENVIO';
INSERT @r VALUES ('Cliente', @@ROWCOUNT);

DELETE g FROM concepto_gastos_proveedores g
JOIN concepto_gastos c ON c.congas_id = g.congas_id
WHERE c.ConceptoGastoIDRemoto = 96001 AND c.congas_nombre = 'PRUEBA ENVIO';
INSERT @r VALUES ('concepto_gastos_proveedores', @@ROWCOUNT);
DELETE FROM concepto_gastos WHERE ConceptoGastoIDRemoto = 96001 AND congas_nombre = 'PRUEBA ENVIO';
INSERT @r VALUES ('concepto_gastos', @@ROWCOUNT);
DELETE FROM proveedores WHERE ProveedorIDRemoto = 96001 AND prov_razon_social = 'PRUEBA ENVIO';
INSERT @r VALUES ('proveedores', @@ROWCOUNT);

DECLARE @per int = (SELECT per_id FROM empleado WHERE emp_id = @emp AND usu_id = 13089);
DELETE FROM empleado WHERE emp_id = @emp AND usu_id = 13089;
INSERT @r VALUES ('empleado', @@ROWCOUNT);
DELETE FROM Personas WHERE per_id = @per AND per_nombre = 'PRUEBA' AND per_apellido = 'ENVIO';
INSERT @r VALUES ('Personas', @@ROWCOUNT);
DELETE FROM usuario WHERE usu_id = 13089 AND usu_usuario = 'envio_api';
INSERT @r VALUES ('usuario (copia local en iFinanPru)', @@ROWCOUNT);

SELECT tabla, filas FROM @r ORDER BY paso;

IF @Aplicar = 1
BEGIN
    COMMIT;
    PRINT 'Datos de prueba borrados.';
END
ELSE
BEGIN
    ROLLBACK;
    PRINT 'Simulacion: no se borro nada. Para borrar, @Aplicar = 1.';
END
