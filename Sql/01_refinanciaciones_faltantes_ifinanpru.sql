-- ============================================================================
-- 01_refinanciaciones_faltantes_ifinanpru.sql
--
-- Compara las refinanciaciones de ComercioPru4002 (iComercio) contra iFinanPru
-- agrega las que faltan, completa las que quedaron a medias (sin cuotas o
-- cobranzas) y vincula con su credito las que no estan vinculadas.
--
-- EJECUTAR EN: la instancia SVBD (ambas bases deben ser visibles desde la misma
--              conexion; si iFinanPru esta en otro servidor, anteponer el linked
--              server en los nombres [iFinanPru].dbo.* con buscar/reemplazar).
--
-- SEGURO POR DEFECTO: @Aplicar = 0 corre todo dentro de una transaccion y hace
--                     ROLLBACK al final (simulacion con conteos reales).
--                     Cambiar a 1 solo despues de revisar el informe.
-- Las que existen con otro documento o valor nominal se informan y no se tocan.
-- IDEMPOTENTE: no inserta lo que ya existe (emp_id + com_id + CreditoID + RefinanciacionID).
--
-- QUE HACE:
--   1) Resuelve el credito destino como lo hace iFinan.Api (AltaRefinanciacion):
--      primero emp_id = EmpresaID de origen y, si no esta, emp_id = 100.
--   2) Resuelve el usuario por NOMBRE (usuario.usu_usuario), no por ID, porque los
--      IDs difieren entre iComercio e iFinan.
--   3) Inserta Refinanciacion, RefinanciacionCuota y RefinanciacionCobranza.
--   4) Vincula: Credito.RefinanciacionID = RefinanciacionID cuando en origen el
--      credito apunta a esa refinanciacion y en destino esta NULL o 0.
--
-- QUE NO HACE: no toca Cuota ni Cobranza de la cuota refinanciada ni la cuenta
--              corriente (eso lo hace AltaRefinanciacion en la API). Para ver esas
--              diferencias usar 02_comparar_creditos_4002.sql.
--
-- Refinanciaciones que NO se pueden insertar (sin credito o sin usuario en destino)
-- se informan en el resultado 2 y se omiten; no se inventan datos.
-- ============================================================================
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @Aplicar          BIT = 0;      -- 0 = simulacion (ROLLBACK) | 1 = aplicar (COMMIT)
DECLARE @ComercioID       INT = NULL;   -- NULL = todos los comercios; ej. 4002 para limitar
DECLARE @IncluirCuotas    BIT = 1;      -- insertar las RefinanciacionCuota que falten
DECLARE @IncluirCobranzas BIT = 1;      -- insertar las RefinanciacionCobranza que falten

-- ----------------------------------------------------------------------------
-- 1) ORIGEN + resolucion de destino
-- ----------------------------------------------------------------------------
IF OBJECT_ID('tempdb..#Origen') IS NOT NULL DROP TABLE #Origen;

SELECT  r.EmpresaID, r.ComercioID, r.CreditoID, r.RefinanciacionID,
        r.Documento, r.TipoDocumentoID, r.ValorNominal, r.ValorCuota, r.ValorAdelanto,
        r.FechaSolicitud, r.Interes, r.CantidadCuotas, r.PcComer, r.EstadoID,
        r.FechaCreacion, r.FechaComerAnula,
        su.usuario                AS UsuarioNombre,
        dc.emp_id                 AS DestEmpID,
        du.usu_id                 AS DestUsuID,
        CASE WHEN dc.emp_id IS NULL THEN 'FALTA - sin credito en iFinanPru'
             WHEN EXISTS (SELECT 1 FROM iFinanPru.dbo.Refinanciacion f
                          WHERE f.emp_id = dc.emp_id AND f.com_id = r.ComercioID
                            AND f.CreditoID = r.CreditoID AND f.RefinanciacionID = r.RefinanciacionID
                            AND (f.Documento <> r.Documento OR f.ValorNominal <> r.ValorNominal))
                  THEN 'EXISTE CON DATOS DISTINTOS - revisar a mano'
             WHEN EXISTS (SELECT 1 FROM iFinanPru.dbo.Refinanciacion f
                          WHERE f.emp_id = dc.emp_id AND f.com_id = r.ComercioID
                            AND f.CreditoID = r.CreditoID AND f.RefinanciacionID = r.RefinanciacionID)
                  THEN 'YA EXISTE'
             WHEN du.usu_id IS NULL THEN 'FALTA - usuario inexistente en iFinanPru'
             ELSE 'FALTA - se puede insertar'
        END                       AS Estado
INTO    #Origen
FROM    ComercioPru4002.dbo.Refinanciacion r
LEFT JOIN ComercioPru4002.dbo.Usuario su ON su.UsuarioID = r.UsuarioID
OUTER APPLY (SELECT TOP 1 c.emp_id
             FROM   iFinanPru.dbo.Credito c
             WHERE  c.com_id = r.ComercioID AND c.CreditoID = r.CreditoID
                    AND c.emp_id IN (r.EmpresaID, 100)
             ORDER BY CASE WHEN c.emp_id = r.EmpresaID THEN 0 ELSE 1 END) dc
OUTER APPLY (SELECT TOP 1 u.usu_id
             FROM   iFinanPru.dbo.usuario u
             WHERE  u.usu_usuario COLLATE DATABASE_DEFAULT = su.usuario COLLATE DATABASE_DEFAULT) du
WHERE   (@ComercioID IS NULL OR r.ComercioID = @ComercioID);

-- Resultado 1: resumen
SELECT '1-RESUMEN' AS Seccion, Estado, COUNT(*) AS Cantidad
FROM   #Origen GROUP BY Estado ORDER BY Estado;

-- Resultado 2: detalle de las que faltan (y por que no se pueden insertar)
SELECT '2-FALTANTES' AS Seccion, Estado, EmpresaID, ComercioID, CreditoID, RefinanciacionID,
       Documento, TipoDocumentoID, ValorNominal, CantidadCuotas, FechaSolicitud,
       UsuarioNombre, DestEmpID, DestUsuID
FROM   #Origen
WHERE  Estado <> 'YA EXISTE'
ORDER BY Estado, ComercioID, CreditoID, RefinanciacionID;

-- Resultado 3: informativo - refis existentes en ambos lados con distinta cantidad de cuotas
SELECT '3-INFO cuotas distintas (se agregan las que faltan)' AS Seccion,
       o.ComercioID, o.CreditoID, o.RefinanciacionID,
       (SELECT COUNT(*) FROM ComercioPru4002.dbo.RefinanciacionCuota s
         WHERE s.EmpresaID = o.EmpresaID AND s.ComercioID = o.ComercioID
           AND s.CreditoID = o.CreditoID AND s.RefinanciacionID = o.RefinanciacionID) AS CuotasOrigen,
       (SELECT COUNT(*) FROM iFinanPru.dbo.RefinanciacionCuota d
         WHERE d.emp_id = o.DestEmpID AND d.com_id = o.ComercioID
           AND d.CreditoID = o.CreditoID AND d.RefinanciacionID = o.RefinanciacionID) AS CuotasDestino
FROM   #Origen o
WHERE  o.Estado = 'YA EXISTE'
  AND (SELECT COUNT(*) FROM ComercioPru4002.dbo.RefinanciacionCuota s
        WHERE s.EmpresaID = o.EmpresaID AND s.ComercioID = o.ComercioID
          AND s.CreditoID = o.CreditoID AND s.RefinanciacionID = o.RefinanciacionID)
   <> (SELECT COUNT(*) FROM iFinanPru.dbo.RefinanciacionCuota d
        WHERE d.emp_id = o.DestEmpID AND d.com_id = o.ComercioID
          AND d.CreditoID = o.CreditoID AND d.RefinanciacionID = o.RefinanciacionID);

-- Resultado 4: creditos cuyo vinculo cambiaria (verificacion previa al UPDATE)
SELECT '4-VINCULOS A ACTUALIZAR' AS Seccion, o.ComercioID, o.CreditoID,
       o.RefinanciacionID AS RefiNueva, dc.RefinanciacionID AS RefinanciacionID_Actual_iFinan, dc.emp_id
FROM   #Origen o
JOIN   ComercioPru4002.dbo.Credito sc
         ON sc.EmpresaID = o.EmpresaID AND sc.ComercioID = o.ComercioID AND sc.CreditoID = o.CreditoID
        AND sc.RefinanciacionID = o.RefinanciacionID
JOIN   iFinanPru.dbo.Credito dc
         ON dc.emp_id = o.DestEmpID AND dc.com_id = o.ComercioID AND dc.CreditoID = o.CreditoID
WHERE  o.Estado IN ('FALTA - se puede insertar', 'YA EXISTE')
  AND  (dc.RefinanciacionID IS NULL OR dc.RefinanciacionID = 0);

-- ----------------------------------------------------------------------------
-- 2) INSERCION (transaccional)
-- ----------------------------------------------------------------------------
DECLARE @nRefi INT = 0, @nCuotas INT = 0, @nCobr INT = 0, @nVinc INT = 0;

-- Los tipos de fecha de iFinan pueden ser datetime (no admite < 1753): se normaliza a NULL.
DECLARE @tFechaAnula SYSNAME =
  (SELECT TYPE_NAME(c.user_type_id) FROM iFinanPru.sys.columns c
    WHERE c.object_id = OBJECT_ID('iFinanPru.dbo.Refinanciacion') AND c.name = 'FechaComerAnula');

BEGIN TRY
    BEGIN TRAN;

    -- 2.1 Refinanciacion -----------------------------------------------------
    IF COLUMNPROPERTY(OBJECT_ID('iFinanPru.dbo.Refinanciacion'), 'RefinanciacionID', 'IsIdentity') = 1
        SET IDENTITY_INSERT iFinanPru.dbo.Refinanciacion ON;

    INSERT INTO iFinanPru.dbo.Refinanciacion
        (RefinanciacionID, CreditoID, com_id, emp_id, Documento, TipoDocumentoID,
         Interes, Gasto, Comision, CantidadCuotas, usu_id, pcComer,
         ValorNominal, ValorCuota, FechaSolicitud, ValorAdelanto, FechaCreacion,
         est_id, FechaComerAnula)
    SELECT  o.RefinanciacionID, o.CreditoID, o.ComercioID, o.DestEmpID, o.Documento, o.TipoDocumentoID,
            o.Interes, 0, 0, o.CantidadCuotas, o.DestUsuID, o.PcComer,
            o.ValorNominal, o.ValorCuota, o.FechaSolicitud, o.ValorAdelanto, o.FechaCreacion,
            o.EstadoID,
            CASE WHEN @tFechaAnula = 'datetime' AND o.FechaComerAnula < '17530101' THEN NULL
                 ELSE o.FechaComerAnula END
    FROM    #Origen o
    WHERE   o.Estado = 'FALTA - se puede insertar';
    SET @nRefi = @@ROWCOUNT;

    IF COLUMNPROPERTY(OBJECT_ID('iFinanPru.dbo.Refinanciacion'), 'RefinanciacionID', 'IsIdentity') = 1
        SET IDENTITY_INSERT iFinanPru.dbo.Refinanciacion OFF;

    -- 2.2 RefinanciacionCuota ------------------------------------------------
    IF @IncluirCuotas = 1
    BEGIN
        IF COLUMNPROPERTY(OBJECT_ID('iFinanPru.dbo.RefinanciacionCuota'), 'RefinanciacionCuotaID', 'IsIdentity') = 1
            SET IDENTITY_INSERT iFinanPru.dbo.RefinanciacionCuota ON;

        INSERT INTO iFinanPru.dbo.RefinanciacionCuota
            (RefinanciacionCuotaID, RefinanciacionID, CreditoID, com_id, emp_id, Documento, TipoDocumentoID,
             CantidadCuotas, Importe, ImportePago, ImportePagoPunitorios, FechaVencimiento, FechaUltimoPago)
        SELECT  s.RefinanciacionCuotaID, s.RefinanciacionID, s.CreditoID, s.ComercioID, o.DestEmpID,
                s.Documento, s.TipoDocumentoID, s.CantidadCuotas, s.Importe, s.ImportePago,
                s.ImportePagoPunitorios, s.FechaVencimiento, s.FechaUltimoPago
        FROM    #Origen o
        JOIN    ComercioPru4002.dbo.RefinanciacionCuota s
                  ON s.EmpresaID = o.EmpresaID AND s.ComercioID = o.ComercioID
                 AND s.CreditoID = o.CreditoID AND s.RefinanciacionID = o.RefinanciacionID
        WHERE   o.Estado IN ('FALTA - se puede insertar', 'YA EXISTE')
          AND   NOT EXISTS (SELECT 1 FROM iFinanPru.dbo.RefinanciacionCuota d
                            WHERE d.emp_id = o.DestEmpID AND d.com_id = s.ComercioID
                              AND d.CreditoID = s.CreditoID AND d.RefinanciacionID = s.RefinanciacionID
                              AND d.RefinanciacionCuotaID = s.RefinanciacionCuotaID);
        SET @nCuotas = @@ROWCOUNT;

        IF COLUMNPROPERTY(OBJECT_ID('iFinanPru.dbo.RefinanciacionCuota'), 'RefinanciacionCuotaID', 'IsIdentity') = 1
            SET IDENTITY_INSERT iFinanPru.dbo.RefinanciacionCuota OFF;
    END

    -- 2.3 RefinanciacionCobranza ---------------------------------------------
    IF @IncluirCobranzas = 1
    BEGIN
        IF COLUMNPROPERTY(OBJECT_ID('iFinanPru.dbo.RefinanciacionCobranza'), 'RefinanciacionCobranzaID', 'IsIdentity') = 1
            SET IDENTITY_INSERT iFinanPru.dbo.RefinanciacionCobranza ON;

        INSERT INTO iFinanPru.dbo.RefinanciacionCobranza
            (RefinanciacionCobranzaID, RefinanciacionCuotaID, RefinanciacionID, CreditoID, com_id, emp_id,
             Documento, TipoDocumentoID, ImportePago, ImportePagoPunitorios, Interes, PunitoriosCalc,
             FechaPago, FechaVencimiento, TipoPagoID, PagoRev, FechaRev, GestionID, RefinanciacionCobranzaIDRev)
        SELECT  s.RefinanciacionCobranzaID, s.RefinanciacionCuotaID, s.RefinanciacionID, s.CreditoID, s.ComercioID, o.DestEmpID,
                s.Documento, s.TipoDocumentoID, s.ImportePago, s.ImportePagoPunitorios, 0, s.PunitoriosCalc,
                s.FechaPago, s.FechaVencimiento, s.TipoPagoID, s.PagoRev, s.FechaRev, s.GestionID, s.RefinanciacionCobranzaIDRev
        FROM    #Origen o
        JOIN    ComercioPru4002.dbo.RefinanciacionCobranza s
                  ON s.EmpresaID = o.EmpresaID AND s.ComercioID = o.ComercioID
                 AND s.CreditoID = o.CreditoID AND s.RefinanciacionID = o.RefinanciacionID
        WHERE   o.Estado IN ('FALTA - se puede insertar', 'YA EXISTE')
          AND   NOT EXISTS (SELECT 1 FROM iFinanPru.dbo.RefinanciacionCobranza d
                            WHERE d.emp_id = o.DestEmpID AND d.com_id = s.ComercioID
                              AND d.CreditoID = s.CreditoID AND d.RefinanciacionID = s.RefinanciacionID
                              AND d.RefinanciacionCuotaID = s.RefinanciacionCuotaID
                              AND d.RefinanciacionCobranzaID = s.RefinanciacionCobranzaID);
        SET @nCobr = @@ROWCOUNT;

        IF COLUMNPROPERTY(OBJECT_ID('iFinanPru.dbo.RefinanciacionCobranza'), 'RefinanciacionCobranzaID', 'IsIdentity') = 1
            SET IDENTITY_INSERT iFinanPru.dbo.RefinanciacionCobranza OFF;
    END

    -- 2.4 Vinculo con el credito ----------------------------------------------
    UPDATE  dc
    SET     dc.RefinanciacionID = o.RefinanciacionID
    FROM    #Origen o
    JOIN    ComercioPru4002.dbo.Credito sc
              ON sc.EmpresaID = o.EmpresaID AND sc.ComercioID = o.ComercioID AND sc.CreditoID = o.CreditoID
             AND sc.RefinanciacionID = o.RefinanciacionID
    JOIN    iFinanPru.dbo.Credito dc
              ON dc.emp_id = o.DestEmpID AND dc.com_id = o.ComercioID AND dc.CreditoID = o.CreditoID
    WHERE   o.Estado IN ('FALTA - se puede insertar', 'YA EXISTE')
      AND  (dc.RefinanciacionID IS NULL OR dc.RefinanciacionID = 0);
    SET @nVinc = @@ROWCOUNT;

    -- Informe final
    SELECT '5-RESULTADO' AS Seccion,
           CASE WHEN @Aplicar = 1 THEN 'APLICADO (COMMIT)' ELSE 'SIMULACION (ROLLBACK)' END AS Modo,
           @nRefi AS RefinanciacionesInsertadas, @nCuotas AS CuotasInsertadas,
           @nCobr AS CobranzasInsertadas, @nVinc AS CreditosVinculados;

    IF @Aplicar = 1 COMMIT TRAN ELSE ROLLBACK TRAN;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRAN;
    SELECT '5-ERROR (se hizo ROLLBACK, no se modifico nada)' AS Seccion,
           ERROR_NUMBER() AS Numero, ERROR_LINE() AS Linea, ERROR_MESSAGE() AS Mensaje;
END CATCH
