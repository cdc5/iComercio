# Envíos de iComercio: cómo era, cómo es ahora y cómo migrar

Documento generado el 2026-12-12. Resume el trabajo de las sesiones del 25/10 al 12/12/2026.
No contiene contraseñas: las claves cifradas están en `D:\Desarrollo\envio_api_config.txt` (sensible, no commitear).

---

## 1. Por qué se hizo

Las refinanciaciones (y otros envíos) de las sucursales iComercio llegaban mal al servidor.
Decisión del 07/12/2026: **el iFinan anterior se retira**, así que las correcciones del servidor se hicieron
**solo en la API nueva** (`D:\Desarrollo\ifinan-platform\iFinan.Api`, .NET 9, puerto 8282, autenticación JWT).
Para eso iComercio tuvo que aprender a enviar con token JWT.

**Estado real hoy:** producción sigue enviando al iFinan anterior (rumka.ddns.net:82, Basic). **Nada de lo hecho está desplegado.**
Ambos sistemas comparten el servidor SQL, por eso los controles diarios se ven en la plataforma nueva.

---

## 2. Usuarios y claves en iComercio: antes y ahora

### 2.1 Dónde está cada dato

| Dato | Dónde está |
|---|---|
| URL de envío (producción) | Tabla `ConfigurationData` de la base del comercio (`Comercio4002`, cadena `ComercioContext`), campo `RestUrlConexion`. Se edita en la pantalla **Opciones** (`FrmOpciones`). Valor por defecto del código: `http://190.191.95.146:82` |
| URL de envío de prueba | Mismo lugar, `TestRestUrlConexion` (por defecto `:9090`) |
| URL "M" (base de pruebas / API nueva) | Mismo lugar, `RestUrlConexionM` (por defecto `:8282`) |
| Usuario/clave del envío con el iFinan anterior | `iComercio.exe.config` (App.config), claves `EnvioUsuario` y `EnvioClave`, **cifradas** con `CryptMd5Utils` |
| Usuario/clave del envío con la API nueva | **Mismo archivo**, claves `EnvioApiUsuario` y `EnvioApiClave`, cifradas igual. **No están en el App.config del repositorio**: hay que agregarlas en cada equipo |
| Usuario con el que se opera en pantalla | Tabla `Usuario` de la base del comercio (login de iComercio) |

La clase `Rest\CredencialesEnvio.cs` lee y descifra las cuatro claves. `Principal.cs` crea `RestApi(usu.usuario, usu.pass, RestUrlConexion)`
con el usuario logueado, y `RestApi` decide con qué credenciales envía.

### 2.2 Cómo funcionaba antes (rama `master`)

- Todos los envíos usaban **Basic** con el **usuario logueado en iComercio** (`usu.usuario` / `usu.pass`).
- Problema: el servidor busca ese usuario por nombre; si el usuario de la sucursal no existía o no tenía permiso en iFinan, el envío se rechazaba o se atribuía mal.

### 2.3 Paso intermedio (commit `b6e5737`, 25/10, ya en la rama de trabajo)

- Todos los envíos usan **Basic con un usuario fijo `envio`** (iFinan anterior), tomado de `EnvioUsuario`/`EnvioClave` del config.
- Excepción: los `PUT api/solicitarFondos...` (actualizar/confirmar solicitud de fondos) siguen usando el usuario logueado, porque el servidor identifica al empleado por su nombre.
- Script para crear ese usuario: `Sql\crear_usuario_envio.sql` (base `iWeb` del iFinan anterior).
- **Regla importante:** nunca iniciar sesión con `envio` en la API nueva ni en iFinan.Web mientras el iFinan anterior se use: ese login convierte la clave a BCrypt y el anterior deja de validarla.

### 2.4 Ahora (commit `f785cd3`, rama `feature/envio-api-jwt`)

`RestApi.CrearAutenticador` decide así:

1. Si el config tiene `EnvioApiUsuario` **y** `EnvioApiClave` → **API nueva con JWT**:
   - pide un token en `POST api/auth/token` con el usuario `envio_api`;
   - lo guarda en memoria por URL+usuario y lo reutiliza hasta 5 minutos antes de vencer;
   - lo manda como `Authorization: Bearer ...`;
   - ante un 401 descarta el token y lo pide de nuevo;
   - los `PUT api/solicitarFondos...` siguen usando el usuario logueado (también con JWT).
2. Si no están esas claves pero sí `EnvioUsuario`/`EnvioClave` → Basic con `envio` (iFinan anterior), igual que en 2.3.
3. Si no hay ninguna → Basic con el usuario logueado (comportamiento original).

Cambios adicionales en `RestApi`:
- La API nueva responde en camelCase; se registró un deserializador que lo tolera.
- Un rechazo de la API (código no 2xx) **ya no se toma como envío correcto**: antes, el JSON de error se deserializaba como objeto vacío y la transmisión quedaba marcada como enviada.

**Consecuencia:** iComercio es "dual". La misma versión del programa sirve para las dos APIs; lo que cambia es el `.config` y la URL.
Se probó contra la API nueva (empresa 99). **No se probó la versión nueva contra el iFinan anterior** (no debería afectarla, pero conviene una prueba antes de instalarla en todas las PCs).

---

## 3. Qué se modificó

### 3.1 iComercio (`D:\Desarrollo\iComercio`, rama `feature/envio-api-jwt`, pusheada)

| Archivo | Cambio |
|---|---|
| `Rest\JwtAuthenticator.cs` (nuevo) | Pide y cachea el token JWT |
| `Rest\CredencialesEnvio.cs` | Lee `EnvioApiUsuario`/`EnvioApiClave` además de `EnvioUsuario`/`EnvioClave` |
| `Rest\RestApi.cs` | Elección de autenticación, deserializador camelCase, rechazo de respuestas no 2xx |
| `iComercio.csproj` | Incluye los archivos nuevos |
| `Sql\crear_usuario_envio_api.sql` | Crea el usuario `envio_api` en `iWeb` y sus empresas |
| `Sql\03_borrar_datos_prueba_envio_api.sql` | Borra los datos de prueba de la empresa 99 |
| `Sql\01_refinanciaciones_faltantes_ifinanpru.sql` y `02_comparar_creditos_4002.sql` | Reparación/comparación de refinanciaciones faltantes (de la rama `feature/iComer-jwt-dotnet`, no ejecutados) |

Además la rama incluye (de `feature/iComer-jwt-dotnet`): **Cancelar refinanciación ya no graba**, mejor log de errores al modificar cliente, `GetComercio` devuelve el comercio principal cuando la base pedida es la empresa principal (incluida la 99).

`App.config` quedó **modificado sin commitear** (solo apunta la cadena `ComercioContext` a la base de pruebas `ComercioPru4002` en 192.168.100.2). **No commitearlo ni copiarlo a producción tal cual.**

### 3.2 API nueva (`D:\Desarrollo\ifinan-platform`, rama `feature/envio-icomercio-jwt`, pusheada)

Correcciones para que los envíos de iComercio entren bien (todas verificadas contra la empresa 99):

- Ruta de alta de cobranzas corregida.
- Baja de cobranza y cobranza de refinanciación: ya no pisan el ID.
- Anular crédito: orden de borrado correcto (el modelo EF no declara relaciones, el orden es explícito).
- DTOs de recibo y cliente con campos opcionales (nullables).
- Depósitos/transferencias: identidad (`TransDep`) corregida.
- Subida de archivos: el campo se llama `content`.
- Se quitó `AutoDetectChanges` donde producía duplicados; nueva ayuda para no duplicar imputaciones en cuenta corriente (`Infrastructure/Data/ImputacionCuentaCorrienteExtensions.cs`).
- `AltaPago` rechaza si no hay CAP/solicitud asociada.
- **Solicitud de fondos portada** al servicio nuevo: `SolicitarFondosService`, entidades `SolicitudFondo` y `SolicitudFondoConceptoGastoProveedor`, DTOs, estados 87/59 en CAP, recibo anulado 98, y el controlador toma el usuario del token (`NameIdentifier`/`sub`).
- Historial: un commit incluyó por error dos archivos web de CRM (`Sidebar.tsx`, `router/index.tsx`) y otro commit posterior los revirtió. Conviene **squash** al integrar.

`main` de ifinan-platform tiene solo `8e28f54`, que tiene fallas: **no desplegarlo solo**, desplegar desde la rama.

### 3.3 Qué se probó

Con un programa de prueba que usa el `RestApi` real de iComercio (no las pantallas) contra la empresa 99 (base `iFinanPru`):
créditos, cobranzas, arreglo, pago anticipado, refinanciación, recibos, depósitos, archivos, CAP/FF/pago, clientes, consultas y solicitud de fondos (incluye actualizar y confirmar).

---

## 4. Pendientes y fallas conocidas

- **Baja de gasto** busca por el ID equivocado (igual que el servidor anterior).
- **Reenvíos:** un depósito reenviado duplica el registro; los reenvíos de CAP, FF y cobranza de refinanciación se rechazan.
- **Proveedores y conceptos de gasto:** sin probar; sus bajas usan una URL distinta a la que tiene la API.
- **Actualizar/confirmar solicitud de fondos** usa el usuario de la persona: debe existir como empleado. Su primer login en la API nueva pasa la clave a BCrypt y rompe su login en el iFinan anterior (se revierte con `ifinan-platform\...\sql\restaurar_hash_legacy_usuario.sql`).
- El formulario web de nueva solicitud no manda campos obligatorios; la autorización por extracción bancaria no devuelve cuenta.
- `envio_api` hoy solo tiene acceso a la empresa 99.
- Versión nueva de iComercio sin probar contra el iFinan anterior.

---

## 5. Tareas manuales y scripts que tenés que hacer vos

### A. Antes de migrar (preparación)

1. **Revisar y unir las ramas.**
   - ifinan-platform: hacer squash/rebase de `feature/envio-icomercio-jwt` (por los 2 archivos de CRM) y llevarla a `main`.
   - iComercio: llevar `feature/envio-api-jwt` a `master` **sin** el cambio local de `App.config`.
2. **Limpiar los datos de prueba** (empresa 99, iFinanPru), detalle en la sección 6:
   - Abrir `Sql\03_borrar_datos_prueba_envio_api.sql` en SSMS.
   - Ejecutarlo primero tal cual (`@Aplicar = 0`): simula en una transacción y muestra cuántas filas borraría.
   - Si los números son razonables, cambiar a `@Aplicar = 1` y ejecutar.
   - Restaura los créditos 996/997. No toca el usuario `envio_api` de iWeb.
   - Volver a correrlo con `@Aplicar = 0` para confirmar que todo da 0.
3. **Decidir si ejecutar `Sql\01_refinanciaciones_faltantes_ifinanpru.sql`** (repara las refinanciaciones que no entraron): primero con `@Aplicar = 0` en SVBD, revisar el informe, recién después `@Aplicar = 1`. Usar `02_comparar_creditos_4002.sql` para ver diferencias de créditos.
4. **Probar la versión nueva de iComercio contra el iFinan anterior** (sin las claves `EnvioApi*` en el config) para confirmar que no cambia nada.

### B. Servidor (API nueva)

5. **Desplegar iFinan.Api desde la rama** (no desde `main` solo). Verificar que responda en el puerto 8282 y que `POST api/auth/token` funcione.
6. **Crear/actualizar el usuario `envio_api` en producción:** ejecutar `Sql\crear_usuario_envio_api.sql` en la base `iWeb`, **después de editar la lista de empresas** (la línea `INSERT INTO @empresas VALUES (99)` → agregar `(1), (2), (3), (100)` o las que correspondan). Es idempotente: volver a ejecutarlo restaura el hash y agrega accesos.
7. **No iniciar sesión con `envio` en la API nueva ni en iFinan.Web** mientras el anterior siga en uso.
8. Si algún usuario operador ya inició sesión en la API nueva y dejó de poder entrar al iFinan anterior: `restaurar_hash_legacy_usuario.sql`.

### C. En cada PC con iComercio

9. **Instalar la versión nueva** de iComercio (compilada de la rama integrada).
10. **Agregar al `iComercio.exe.config`**, dentro de `<appSettings>`, las dos líneas `EnvioApiUsuario` y `EnvioApiClave` (están en `D:\Desarrollo\envio_api_config.txt`). Sin ellas la PC sigue enviando al iFinan anterior.
11. **Cambiar la URL de envío** en Opciones (`RestUrlConexion`, y `TestRestUrlConexion` si usa test) a la de la API nueva (`:8282`). **Las claves y la URL se cambian juntas**: claves de API nueva con URL del anterior (o al revés) hace que los envíos fallen.
12. Reabrir iComercio (o guardar Opciones para reiniciar el cliente REST) y **probar desde las pantallas**: un alta de crédito, una cobranza, una refinanciación, un arreglo y una solicitud de fondos. Mirar el log (log4net) si algo se rechaza.
13. Migrar **de a una sucursal**, y para volver atrás basta con quitar las dos claves `EnvioApi*` y devolver la URL anterior.

### D. Después

14. Atender los pendientes de la sección 4 antes de apagar el iFinan anterior (en especial reenvíos y baja de gasto).
15. Cuando el iFinan anterior se retire: quitar `EnvioUsuario`/`EnvioClave` y el usuario `envio` de `iWeb`.

---

## 6. Script de borrado de datos de prueba (detalle)

Archivo: `D:\Desarrollo\iComercio\Sql\03_borrar_datos_prueba_envio_api.sql` (commiteado y pusheado). **No fue ejecutado**: lo ejecutás vos.
Solo se contaron las filas que cada `DELETE`/`UPDATE` afectaría, pasando los filtros a `SELECT COUNT(*)`; no se modificó nada.

**Dónde:** base `iFinanPru` (empresa 99, comercio 4002), en el servidor SQL compartido.

**Cómo ejecutarlo**
1. Abrir el script en SSMS y ejecutarlo tal cual. `@Aplicar = 0` (valor por defecto) hace todo dentro de una transacción, devuelve una tabla `tabla / filas` con lo que borraría y hace `ROLLBACK`. Imprime "Simulacion: no se borro nada".
2. Revisar la tabla. Si coincide con lo esperado, cambiar `DECLARE @Aplicar bit = 0;` por `1` y ejecutar de nuevo: hace `COMMIT` e imprime "Datos de prueba borrados".
3. Tiene `XACT_ABORT ON`: si algo falla, se deshace todo.

**Qué borra (en este orden, porque el modelo no declara claves foráneas y el orden importa)**

| Grupo | Tablas | Filtro |
|---|---|---|
| Cuenta corriente | `imputacion_cuenta_corriente` | emp 99, com 4002, desde 07/12/2026, con `IDRemoto` 960000–969999 o 990000–990999, o los `icc_id` generados por la API durante las pruebas |
| Solicitudes de fondos y relacionados | `autorizaciones`, `solicitudes_fondos_concepto_gastos_proveedores`, `pagos`, `CapDetalle`, `Cap`, `FF`, `gastos`, `Recibo`, `transferencias_depositos`, `solicitudes_fondos` | IDs de prueba entre 96000 y 96999 (y los 5 depósitos 140789–140793) |
| Créditos previos 996 y 997 | `Credito`, `Cuota` | **no se borran**: se desvincula la refinanciación de prueba (9001, 9002) y se restaura la cuota 1 del crédito 996 (`ImportePago = 0`, `FechaUltimoPago = NULL`) solo si existe la cobranza de prueba (`PcComer = 'PRUEBA'`) |
| Créditos de prueba | `Cobranza`, `RefinanciacionCobranza`, `RefinanciacionCuota`, `Refinanciacion`, `Cuota`, `CreditoAnulado`, `Credito` | créditos 9600, 9601, 9620 y refinanciaciones 9001, 9002, 9620 |
| Control diario y cliente | `ControlDiario`, `Cliente` | control del 01/01/2020; cliente documento 99000001, DNI, apellido `ENVIO` |
| Datos de apoyo | `concepto_gastos_proveedores`, `concepto_gastos`, `proveedores` | ID remoto 96001, nombre `PRUEBA ENVIO` |
| Empleado de prueba | `empleado`, `Personas`, `usuario` (copia local en iFinanPru) | usuario 13089 `envio_api`, persona `PRUEBA ENVIO` |

**Qué NO toca**
- El usuario `envio_api` de **iWeb**: iComercio lo necesita para enviar. Tampoco sus accesos por empresa.
- Ningún dato real de la empresa 99 ni de otros comercios: todos los filtros combinan empresa, comercio, rangos de ID de prueba y marcas (`PRUEBA`, `PRUEBA ENVIO`, `ENVIO`).

**Verificación recomendada después de aplicar**
- Volver a ejecutarlo con `@Aplicar = 0`: todas las filas de la tabla de resultados deberían dar 0.
- Mirar que los créditos 996 y 997 tengan `RefinanciacionID` nulo y `Cancelado` como antes.

**Importante:** si después repetís pruebas de solicitud de fondos contra la empresa 99, hay que volver a crear el empleado/usuario 13089 en iFinanPru, que este script elimina. El usuario `envio_api` de iWeb no se ve afectado.

---

## 7. Resto de los scripts SQL del repositorio

Todos en `D:\Desarrollo\iComercio\Sql\`.

| Script | Base / servidor | Para qué sirve | Cuándo correrlo |
|---|---|---|---|
| `crear_usuario_envio.sql` | `iWeb` del iFinan anterior | Crea el usuario `envio` (clave solo como hash legacy). Idempotente | Solo si falta ese usuario en el iFinan anterior |
| `crear_usuario_envio_api.sql` | `iWeb` | Crea/actualiza `envio_api` y sus empresas en `UsuarioAcceso`. Idempotente | **Paso de migración:** editar la lista de empresas antes |
| `01_refinanciaciones_faltantes_ifinanpru.sql` | SVBD (ComercioPru4002 + iFinanPru visibles juntas) | Agrega las refinanciaciones que no llegaron, completa las incompletas y las vincula al crédito. `@Aplicar = 0` simula | Opcional: reparación de refinanciaciones pasadas. Primero simular |
| `02_comparar_creditos_4002.sql` | SVBD | Solo compara créditos entre iComercio e iFinan; informa diferencias | Para diagnosticar |
| `03_borrar_datos_prueba_envio_api.sql` | `iFinanPru` | Borra los datos de prueba (sección 6) | **Antes de migrar**, para dejar la 99 limpia |
| `reparar_acceso_comer_base_pruebas.sql` | base de pruebas | Repara el acceso del usuario `comer` a la base de pruebas | Solo si falla la base de pruebas |
| `sp_Walrus_*.sql` (3 archivos) | base del comercio | Procedimientos almacenados de cuenta corriente y cobranzas vencidas | No forman parte de esta migración |

Script fuera de este repositorio, en ifinan-platform: `...\sql\restaurar_hash_legacy_usuario.sql` (restaura el hash legacy de un usuario que ya hizo login en la API nueva y quedó sin poder entrar al iFinan anterior).

---

## 8. Cómo volver atrás

Quitar `EnvioApiUsuario`/`EnvioApiClave` del `.config` y restaurar `RestUrlConexion` al iFinan anterior. No hay cambios de esquema en las bases de iComercio.
