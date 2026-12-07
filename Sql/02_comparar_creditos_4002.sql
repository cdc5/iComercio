-- ============================================================================
-- 02_comparar_creditos_4002.sql   (SOLO LECTURA - no modifica nada)
--
-- Compara los creditos 547, 548 y 549 del comercio 4002 entre
--   ORIGEN : ComercioPru4002 (iComercio)
--   DESTINO: iFinanPru       (iFinan)
-- Credito, Cuota, Cobranza y el vinculo con Refinanciacion.
--
-- EJECUTAR EN: la instancia SVBD (ambas bases visibles desde la misma conexion).
-- Cada resultado trae la columna Seccion; solo se listan filas con problemas.
-- Para cambiar el alcance, editar @ComercioID y la lista de creditos.
-- ============================================================================
SET NOCOUNT ON;

DECLARE @ComercioID INT = 4002;
DECLARE @Creditos TABLE (CreditoID INT PRIMARY KEY);
INSERT INTO @Creditos (CreditoID) VALUES (547), (548), (549);

-- ----------------------------------------------------------------------------
-- A) CREDITO
-- ----------------------------------------------------------------------------
SELECT  'A-CREDITO' AS Seccion,
        COALESCE(s.ComercioID, d.com_id) AS ComercioID,
        COALESCE(s.CreditoID, d.CreditoID) AS CreditoID,
        s.EmpresaID AS EmpOrigen, d.emp_id AS EmpDestino,
        CASE WHEN d.CreditoID IS NULL THEN 'SOLO EN ORIGEN (falta en iFinanPru)'
             WHEN s.CreditoID IS NULL THEN 'SOLO EN DESTINO'
             ELSE 'DIFERENTE' END AS Resultado,
        CONCAT(
          CASE WHEN s.ValorNominal   <> d.ValorNominal   THEN 'ValorNominal('   + CONVERT(VARCHAR(30), s.ValorNominal)   + ' <> ' + CONVERT(VARCHAR(30), d.ValorNominal)   + ') ' END,
          CASE WHEN s.ValorCuota     <> d.ValorCuota     THEN 'ValorCuota('     + CONVERT(VARCHAR(30), s.ValorCuota)     + ' <> ' + CONVERT(VARCHAR(30), d.ValorCuota)     + ') ' END,
          CASE WHEN s.Interes        <> d.Interes        THEN 'Interes('        + CONVERT(VARCHAR(30), s.Interes)        + ' <> ' + CONVERT(VARCHAR(30), d.Interes)        + ') ' END,
          CASE WHEN s.CantidadCuotas <> d.CantidadCuotas THEN 'CantidadCuotas(' + CONVERT(VARCHAR(10), s.CantidadCuotas) + ' <> ' + CONVERT(VARCHAR(10), d.CantidadCuotas) + ') ' END,
          CASE WHEN s.Documento      <> d.Documento      THEN 'Documento('      + CONVERT(VARCHAR(12), s.Documento)      + ' <> ' + CONVERT(VARCHAR(12), d.Documento)      + ') ' END,
          CASE WHEN s.Cancelado <> ISNULL(d.Cancelado, 0) THEN 'Cancelado('     + CONVERT(VARCHAR(1), s.Cancelado)       + ' <> ' + ISNULL(CONVERT(VARCHAR(1), d.Cancelado), 'NULL') + ') ' END,
          CASE WHEN ISNULL(s.RefinanciacionID, 0) <> ISNULL(d.RefinanciacionID, 0)
               THEN 'RefinanciacionID(' + ISNULL(CONVERT(VARCHAR(12), s.RefinanciacionID), 'NULL') + ' <> ' + ISNULL(CONVERT(VARCHAR(12), d.RefinanciacionID), 'NULL') + ') ' END,
          CASE WHEN CONVERT(DATE, s.FechaSolicitud) <> CONVERT(DATE, d.FechaSolicitud) THEN 'FechaSolicitud(' + CONVERT(VARCHAR(10), s.FechaSolicitud, 120) + ' <> ' + CONVERT(VARCHAR(10), d.FechaSolicitud, 120) + ') ' END
        ) AS Diferencias
FROM    (SELECT * FROM ComercioPru4002.dbo.Credito WHERE ComercioID = @ComercioID AND CreditoID IN (SELECT CreditoID FROM @Creditos)) s
FULL OUTER JOIN
        (SELECT * FROM iFinanPru.dbo.Credito       WHERE com_id     = @ComercioID AND CreditoID IN (SELECT CreditoID FROM @Creditos)) d
        ON d.com_id = s.ComercioID AND d.CreditoID = s.CreditoID
WHERE   s.CreditoID IS NULL OR d.CreditoID IS NULL
   OR   s.ValorNominal <> d.ValorNominal OR s.ValorCuota <> d.ValorCuota OR s.Interes <> d.Interes
   OR   s.CantidadCuotas <> d.CantidadCuotas OR s.Documento <> d.Documento
   OR   s.Cancelado <> ISNULL(d.Cancelado, 0)
   OR   ISNULL(s.RefinanciacionID, 0) <> ISNULL(d.RefinanciacionID, 0)
   OR   CONVERT(DATE, s.FechaSolicitud) <> CONVERT(DATE, d.FechaSolicitud)
ORDER BY 3;

-- ----------------------------------------------------------------------------
-- B) CUOTAS (clave: Comercio + Credito + CuotaID)
-- ----------------------------------------------------------------------------
SELECT  'B-CUOTA' AS Seccion,
        COALESCE(s.ComercioID, d.com_id) AS ComercioID,
        COALESCE(s.CreditoID, d.CreditoID) AS CreditoID,
        COALESCE(s.CuotaID, d.CuotaID) AS CuotaID,
        CASE WHEN d.CuotaID IS NULL THEN 'SOLO EN ORIGEN (falta en iFinanPru)'
             WHEN s.CuotaID IS NULL THEN 'SOLO EN DESTINO (sobra en iFinanPru)'
             ELSE 'DIFERENTE' END AS Resultado,
        s.Importe AS Importe_O, d.Importe AS Importe_D,
        s.ImportePago AS Pago_O, d.ImportePago AS Pago_D,
        s.ImportePagoPunitorios AS Punit_O, d.ImportePagoPunitorios AS Punit_D,
        s.FechaVencimiento AS Venc_O, d.FechaVencimiento AS Venc_D,
        s.FechaUltimoPago AS UltPago_O, d.FechaUltimoPago AS UltPago_D,
        CONCAT(
          CASE WHEN s.Importe               <> d.Importe               THEN 'Importe '    END,
          CASE WHEN s.Interes               <> d.Interes               THEN 'Interes '    END,
          CASE WHEN s.ImportePago           <> d.ImportePago           THEN 'ImportePago ' END,
          CASE WHEN s.ImportePagoPunitorios <> d.ImportePagoPunitorios THEN 'ImportePagoPunitorios ' END,
          CASE WHEN CONVERT(DATE, s.FechaVencimiento) <> CONVERT(DATE, d.FechaVencimiento) THEN 'FechaVencimiento ' END,
          CASE WHEN ISNULL(CONVERT(DATE, s.FechaUltimoPago), '19000101') <> ISNULL(CONVERT(DATE, d.FechaUltimoPago), '19000101') THEN 'FechaUltimoPago ' END,
          CASE WHEN ISNULL(s.ValorBonificacion, 0) <> ISNULL(d.ValorBonificacion, 0) THEN 'ValorBonificacion ' END
        ) AS CamposDistintos
FROM    (SELECT * FROM ComercioPru4002.dbo.Cuota WHERE ComercioID = @ComercioID AND CreditoID IN (SELECT CreditoID FROM @Creditos)) s
FULL OUTER JOIN
        (SELECT * FROM iFinanPru.dbo.Cuota       WHERE com_id     = @ComercioID AND CreditoID IN (SELECT CreditoID FROM @Creditos)) d
        ON d.com_id = s.ComercioID AND d.CreditoID = s.CreditoID AND d.CuotaID = s.CuotaID
WHERE   s.CuotaID IS NULL OR d.CuotaID IS NULL
   OR   s.Importe <> d.Importe OR s.Interes <> d.Interes
   OR   s.ImportePago <> d.ImportePago OR s.ImportePagoPunitorios <> d.ImportePagoPunitorios
   OR   CONVERT(DATE, s.FechaVencimiento) <> CONVERT(DATE, d.FechaVencimiento)
   OR   ISNULL(CONVERT(DATE, s.FechaUltimoPago), '19000101') <> ISNULL(CONVERT(DATE, d.FechaUltimoPago), '19000101')
   OR   ISNULL(s.ValorBonificacion, 0) <> ISNULL(d.ValorBonificacion, 0)
ORDER BY 3, 4;

-- ----------------------------------------------------------------------------
-- C) COBRANZAS (clave: Comercio + Credito + Cuota + CobranzaID)
-- ----------------------------------------------------------------------------
SELECT  'C-COBRANZA' AS Seccion,
        COALESCE(s.ComercioID, d.com_id) AS ComercioID,
        COALESCE(s.CreditoID, d.CreditoID) AS CreditoID,
        COALESCE(s.CuotaID, d.CuotaID) AS CuotaID,
        COALESCE(s.CobranzaID, d.CobranzaID) AS CobranzaID,
        CASE WHEN d.CobranzaID IS NULL THEN 'SOLO EN ORIGEN (falta en iFinanPru)'
             WHEN s.CobranzaID IS NULL THEN 'SOLO EN DESTINO (sobra en iFinanPru)'
             ELSE 'DIFERENTE' END AS Resultado,
        s.ImportePago AS Pago_O, d.ImportePago AS Pago_D,
        s.ImportePagoPunitorios AS Punit_O, d.ImportePagoPunitorios AS Punit_D,
        s.FechaPago AS FechaPago_O, d.FechaPago AS FechaPago_D,
        s.TipoPagoID AS TipoPago_O, d.TipoPagoID AS TipoPago_D,
        s.PagoRev AS Rev_O, d.PagoRev AS Rev_D,
        CONCAT(
          CASE WHEN s.ImportePago           <> ISNULL(d.ImportePago, 0)  THEN 'ImportePago '  END,
          CASE WHEN s.ImportePagoPunitorios <> d.ImportePagoPunitorios   THEN 'ImportePagoPunitorios ' END,
          CASE WHEN s.Interes               <> d.Interes                 THEN 'Interes '      END,
          CASE WHEN ISNULL(s.PunitoriosCalc, 0) <> d.PunitoriosCalc      THEN 'PunitoriosCalc ' END,
          CASE WHEN CONVERT(DATE, s.FechaPago) <> CONVERT(DATE, d.FechaPago) THEN 'FechaPago ' END,
          CASE WHEN ISNULL(s.TipoPagoID, '') COLLATE DATABASE_DEFAULT <> ISNULL(d.TipoPagoID, '') COLLATE DATABASE_DEFAULT THEN 'TipoPagoID ' END,
          CASE WHEN s.PagoRev <> ISNULL(d.PagoRev, 0)                    THEN 'PagoRev '      END,
          CASE WHEN ISNULL(s.CobranzaIDRev, 0) <> ISNULL(d.CobranzaIDRev, 0) THEN 'CobranzaIDRev ' END,
          CASE WHEN ISNULL(s.RefinanciacionCobranzaID, 0) <> ISNULL(d.RefinanciacionCobranzaID, 0) THEN 'RefinanciacionCobranzaID ' END
        ) AS CamposDistintos
FROM    (SELECT * FROM ComercioPru4002.dbo.Cobranza WHERE ComercioID = @ComercioID AND CreditoID IN (SELECT CreditoID FROM @Creditos)) s
FULL OUTER JOIN
        (SELECT * FROM iFinanPru.dbo.Cobranza       WHERE com_id     = @ComercioID AND CreditoID IN (SELECT CreditoID FROM @Creditos)) d
        ON d.com_id = s.ComercioID AND d.CreditoID = s.CreditoID AND d.CuotaID = s.CuotaID AND d.CobranzaID = s.CobranzaID
WHERE   s.CobranzaID IS NULL OR d.CobranzaID IS NULL
   OR   s.ImportePago <> ISNULL(d.ImportePago, 0) OR s.ImportePagoPunitorios <> d.ImportePagoPunitorios
   OR   s.Interes <> d.Interes OR ISNULL(s.PunitoriosCalc, 0) <> d.PunitoriosCalc
   OR   CONVERT(DATE, s.FechaPago) <> CONVERT(DATE, d.FechaPago)
   OR   ISNULL(s.TipoPagoID, '') COLLATE DATABASE_DEFAULT <> ISNULL(d.TipoPagoID, '') COLLATE DATABASE_DEFAULT
   OR   s.PagoRev <> ISNULL(d.PagoRev, 0)
   OR   ISNULL(s.CobranzaIDRev, 0) <> ISNULL(d.CobranzaIDRev, 0)
   OR   ISNULL(s.RefinanciacionCobranzaID, 0) <> ISNULL(d.RefinanciacionCobranzaID, 0)
ORDER BY 3, 4, 5;

-- ----------------------------------------------------------------------------
-- D) COHERENCIA INTERNA de cada lado: Cuota.ImportePago vs suma de sus Cobranzas
--    (aca suele estar el origen del error: la cuota dice una cosa y sus cobranzas otra)
--    SumaNoRev = cobranzas con PagoRev = 0 ; SumaTodas = todas las filas.
-- ----------------------------------------------------------------------------
SELECT  'D-INCOHERENCIA ORIGEN (iComercio)' AS Seccion, q.ComercioID, q.CreditoID, q.CuotaID,
        q.ImportePago AS Cuota_ImportePago, ISNULL(c.SumaNoRev, 0) AS Cobr_SumaNoRev, ISNULL(c.SumaTodas, 0) AS Cobr_SumaTodas,
        q.ImportePagoPunitorios AS Cuota_Punit, ISNULL(c.PunitNoRev, 0) AS Cobr_PunitNoRev
FROM    ComercioPru4002.dbo.Cuota q
OUTER APPLY (SELECT SUM(CASE WHEN b.PagoRev = 0 THEN b.ImportePago END) AS SumaNoRev,
                    SUM(b.ImportePago) AS SumaTodas,
                    SUM(CASE WHEN b.PagoRev = 0 THEN b.ImportePagoPunitorios END) AS PunitNoRev
             FROM   ComercioPru4002.dbo.Cobranza b
             WHERE  b.EmpresaID = q.EmpresaID AND b.ComercioID = q.ComercioID AND b.CreditoID = q.CreditoID AND b.CuotaID = q.CuotaID) c
WHERE   q.ComercioID = @ComercioID AND q.CreditoID IN (SELECT CreditoID FROM @Creditos)
  AND  (q.ImportePago <> ISNULL(c.SumaNoRev, 0) OR q.ImportePagoPunitorios <> ISNULL(c.PunitNoRev, 0))
UNION ALL
SELECT  'D-INCOHERENCIA DESTINO (iFinanPru)', q.com_id, q.CreditoID, q.CuotaID,
        q.ImportePago, ISNULL(c.SumaNoRev, 0), ISNULL(c.SumaTodas, 0),
        q.ImportePagoPunitorios, ISNULL(c.PunitNoRev, 0)
FROM    iFinanPru.dbo.Cuota q
OUTER APPLY (SELECT SUM(CASE WHEN ISNULL(b.PagoRev, 0) = 0 THEN b.ImportePago END) AS SumaNoRev,
                    SUM(b.ImportePago) AS SumaTodas,
                    SUM(CASE WHEN ISNULL(b.PagoRev, 0) = 0 THEN b.ImportePagoPunitorios END) AS PunitNoRev
             FROM   iFinanPru.dbo.Cobranza b
             WHERE  b.emp_id = q.emp_id AND b.com_id = q.com_id AND b.CreditoID = q.CreditoID AND b.CuotaID = q.CuotaID) c
WHERE   q.com_id = @ComercioID AND q.CreditoID IN (SELECT CreditoID FROM @Creditos)
  AND  (q.ImportePago <> ISNULL(c.SumaNoRev, 0) OR q.ImportePagoPunitorios <> ISNULL(c.PunitNoRev, 0))
ORDER BY 1, 3, 4;

-- ----------------------------------------------------------------------------
-- E) REFINANCIACIONES vinculadas a estos creditos, en ambos lados
-- ----------------------------------------------------------------------------
SELECT  'E-REFINANCIACION' AS Seccion, k.CreditoID,
        sc.RefinanciacionID AS CreditoRefiID_Origen, dc.RefinanciacionID AS CreditoRefiID_Destino,
        (SELECT COUNT(*) FROM ComercioPru4002.dbo.Refinanciacion r WHERE r.ComercioID = @ComercioID AND r.CreditoID = k.CreditoID) AS RefisEnOrigen,
        (SELECT COUNT(*) FROM iFinanPru.dbo.Refinanciacion r       WHERE r.com_id     = @ComercioID AND r.CreditoID = k.CreditoID) AS RefisEnDestino
FROM    @Creditos k
LEFT JOIN ComercioPru4002.dbo.Credito sc ON sc.ComercioID = @ComercioID AND sc.CreditoID = k.CreditoID
LEFT JOIN iFinanPru.dbo.Credito       dc ON dc.com_id     = @ComercioID AND dc.CreditoID = k.CreditoID
ORDER BY k.CreditoID;
