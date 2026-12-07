# ReflexCam Studio

Aplicación Flutter para reservas y galerías privadas de Reflexcam.

## Inicio rápido para Android

La versión usada para generar la APK entregada es Flutter **3.47.4** estable
(Dart **3.13.3**). Se necesitan Git, el SDK de Android, sus licencias aceptadas
y un dispositivo Android o emulador configurado. Comprueba el entorno con
`flutter doctor` y conecta el dispositivo antes de ejecutar:

```shell
git clone https://github.com/Juanes3324/App_reflexcamstudio_momento.git
cd App_reflexcamstudio_momento
flutter pub get
flutter devices
flutter run -d <id-del-dispositivo-android>
```

La configuración Firebase incluida corresponde al proyecto de Reflexcam y solo
está disponible para Android. Ejecutar la app contra ese proyecto usa sus datos
y reglas reales; no hagas pruebas que los modifiquen sin autorización. Para
usar otro proyecto, configura Firebase para Android y habilita Authentication
por correo y Cloud Firestore en ese proyecto. Nunca subas claves privadas,
credenciales ni archivos locales de configuración.

El panel básico puede operar con Firebase Spark. Calendar y videos requieren
servidores externos configurados y desplegados; Wompi y Cloudinary requieren
Cloud Functions y Blaze. No están activados automáticamente al ejecutar la app.

## APK entregada y estructura

La APK entregada el 6 de diciembre de 2026 se generó con el código que quedó
registrado en el commit `45dedacae395783bcda63adf8eed6986eef6b2ef` y sin
configurar los servicios externos opcionales. Su SHA-256 es
`E664E024B9F1EE2AE4276A736475A8B0C596555A21DB7423D559610E411023D4`.
El historial completo está en Git (`git log --oneline`).

Para generar otra APK:

```shell
flutter pub get
flutter build apk --release
```

El resultado queda en `build/app/outputs/flutter-apk/app-release.apk`; `build`
no se versiona. La configuración actual firma la versión release con la clave
debug local: sirve para pruebas, **no es una firma de producción**. Una nueva
compilación puede tener una firma y un hash distintos, y no necesariamente podrá
actualizar una instalación firmada con otra clave. La APK entregada no se
verificó mediante instalación en un teléfono.

El código Flutter está en `lib/`, los recursos en `assets/` y las pruebas en
`test/`. La configuración Android está en `android/`; `firestore.rules`
contiene las reglas propuestas. `calendar-server/`, `video-server/` y
`functions/` contienen integraciones de servidor opcionales, no servicios
desplegados por ejecutar Flutter.

## Funcionalidades conectadas

- **Firebase Authentication:** registro, inicio/cierre de sesión y recuperación de contraseña con correo y clave.
- **Cloud Firestore:** catálogo, perfiles, proyectos y seguimiento persistidos. Las reglas validan las operaciones administrativas y protegen las escrituras.
- **Panel administrativo básico:** gestión de servicios, roles, acceso de cuentas y líneas de tiempo. Puede funcionar en el plan Spark con reglas de Firestore; no requiere Cloud Functions.
- Al iniciar sesión, los perfiles administrativos activos abren el panel directamente y los clientes abren el portal sin opción de administración. La autorización real sigue aplicándose en Firestore Rules. Esta etapa conserva los roles administrativos existentes; la exclusividad de una sola cuenta requiere una revisión y cambio de permisos posterior.
- El portal de clientes incluye transiciones suaves, respuesta visual en botones principales, entrada de tarjetas y animación del progreso. Se respeta la preferencia del sistema para reducir las animaciones; el panel administrativo no incorpora estos efectos.
- Las imágenes predeterminadas de Fotografía de Producto & Branding, Cobertura de Evento y Lookbook & Moda Editorial se incluyen en la app; una URL distinta configurada desde administración tiene prioridad.
- Video Promocional & Reels incluye un video local con sonido que se reproduce al tocar la tarjeta; una URL de imagen personalizada sustituye esta vista previa.
- Los botones de contacto del inicio de sesión y Perfil > Ayuda y soporte abren el chat de WhatsApp Business de Reflexcam; si no se puede abrir, se muestra el número de contacto.
- Al arrancar en Android o iOS, después de comprobar la sesión guardada, se reproduce la animación del águila con sonido durante aproximadamente seis segundos únicamente si no hay una sesión iniciada. Se puede omitir; si el sistema solicita reducir animaciones se omite automáticamente. Si no puede reproducirse, se muestra el error y se permite continuar.
- Al retirar un servicio, se archiva y deja de ofrecerse; su registro se conserva para no romper reservas anteriores.
- En Agendar, el cliente selecciona el servicio desde cero y puede desplegar una explicación de cada adicional antes de decidir si lo agrega.
- **Wompi Colombia:** cuando Cloud Functions está desplegado, el servidor calcula el total desde el catálogo, genera el anticipo del 50% y la firma de integridad. El webhook valida el checksum y actualiza el pago.
- **Solicitudes manuales (preparado para Spark):** la app actualizada permite a cuentas con negocio aprobado enviar solicitudes en Agendar. Administración puede revisar, cotizar, aprobar o rechazar desde Solicitudes y el cliente consulta la respuesta en Mis solicitudes. El importe mostrado al enviar es orientativo: no se efectúa ningún pago ni se confirma la fecha automáticamente. Este flujo requiere desplegar las reglas propuestas; Wompi se conserva como integración futura y no está activo en este modo.
- **Ubicación de reservas:** para una locación externa se puede escribir una dirección o marcar un punto con OpenStreetMap y Geolocator. No hay rastreo en segundo plano.
- **Galerías (plan Spark):** el administrador sube fotos desde Proyectos (icono de foto). La app las comprime a JPEG (< 800 KB) y las guarda en la colección `galleryPhotos` de Firestore. El cliente puede tocar una foto para ampliarla y, en Android, descargarla mediante el selector de archivos del dispositivo. Se descarga la copia comprimida publicada, no el archivo original. Con las reglas propuestas, el cliente consulta únicamente las fotos de proyectos asignados a su negocio. Límite práctico: ~120 fotos por consulta y la cuota gratuita de Firestore. Cloudinary queda como opción futura con Blaze.
- **Videos privados (preparación local, no desplegada):** se está preparando un servicio externo en `video-server/` y una opción para subir MP4 de hasta 500 MiB por proyecto. La opción informa que no está configurada mientras no se defina `VIDEO_SERVICE_URL`. La galería solo consulta videos cuando se configura esa dirección HTTPS. No se han configurado Google Drive ni el servidor, y esta implementación no debe usarse con entregas reales hasta validar la subida, reproducción, permisos y revocación de extremo a extremo. El acceso previsto sigue siendo por negocio, no individual por cliente. El servicio requiere un proyecto con negocio asignado y comprueba la autorización en Firestore antes de enviar video; los archivos no deben compartirse públicamente en Drive.

La preparación de videos usa fragmentos de hasta 8 MiB, pero todavía no reanuda una subida interrumpida entre intentos. Un fallo después de subir puede dejar un archivo privado en Drive sin una publicación confirmada; hay que revisar Drive y la galería antes de reintentar. No hay eliminación del archivo de Drive desde la app. La reproducción usa la sesión de Firebase y vuelve a comprobar los permisos en cada solicitud; no puede retirar contenido ya descargado. Las pruebas actuales usan datos ficticios y un Drive simulado, no prueban cuotas ni la integración real. La configuración Firebase disponible es solo para Android.

La integración opcional de Google Calendar se prepara en `calendar-server/`, pero no se activa hasta configurar y desplegar un servidor externo y la app. Sin ella, la disponibilidad de fechas no está conectada y el estudio debe confirmar cada solicitud.

## Datos de Firebase

La integración usa estas colecciones:

- `bookings/{bookingId}`: `userId`, servicios/adicionales, fecha solicitada, dirección/coordenadas, logística, total, anticipo, estado de reserva, estado y referencia Wompi, fechas de creación y actualización.
- `services/{serviceId}`: catálogo persistido con título, categoría, descripción, precio, imagen, entregable y estado activo.
- `extras/{extraId}`: adicionales persistidos con precio y estado activo.
- `userProfiles/{uid}`: rol, permisos, estado administrativo, nombre de negocio indicado al registrarse (`requestedBusinessName`) y `businessId` asignado por administración.
- `businesses/{businessId}`: negocio cliente (nombre, correo de contacto, activo). El nombre indicado en el registro se muestra como pendiente y no concede acceso a ningún negocio. Un administrador con `users.manage` crea el negocio y asigna la cuenta desde Admin > Negocios/Usuarios; entonces se muestra el nombre del negocio asignado en Inicio y Perfil. El cliente no puede escribir su propio `businessId`. Las cuentas registradas antes de este cambio que aún no tengan negocio muestran que no tienen uno asignado.
- `projects/{projectId}`: proyecto asociado a un cliente, un `businessId` y, opcionalmente, a una reserva; fase actual y progreso en puntos básicos.
- `projects/{bookingId}/history/{changeId}`: historial con estado anterior, estado nuevo, observación, responsable y fecha.
- `projects/{projectId}/timelineBackups/{backupId}`: copia inmutable de las fases anteriores al convertir un proyecto antiguo.
- `serviceRequests/{requestId}`: solicitud manual vinculada a `userId` y `businessId`, con servicios, fecha, ubicación, respuesta y cotización administrativa. Sus títulos son descriptivos y deben verificarse frente al catálogo antes de cotizar.
- `auditLogs/{auditId}`: registro administrativo de cambios sensibles.

Las operaciones administrativas del modo básico se escriben directamente en Firestore y quedan restringidas por Firestore Rules según el rol guardado en `userProfiles/{uid}`. El primer superadministrador se provisiona manualmente desde Firebase Console; la app nunca permite elevar los privilegios de la propia cuenta. Las reglas también protegen las reservas y las relaciones de proyectos/clientes.

Los proyectos nuevos comienzan en 0 %. Desde Admin > Proyectos se selecciona manualmente una de ocho fases: Solicitud recibida (0 %), Cotización y aprobación (14,29 %), Planificación (28,57 %), Producción audiovisual (42,86 %), Edición y postproducción (57,14 %), Revisión (71,43 %), Entrega final (85,71 %) y Proyecto finalizado (100 %). La selección registra los cambios y observaciones en el historial; en Inicio, el cliente consulta el progreso sincronizado y puede desplegar el botón de fase actual para ver todas las fases y sus estados.

Los proyectos antiguos conservan sus fases y su historial hasta que un administrador los convierta individualmente y elija una fase nueva. La conversión guarda una copia de las fases, estado y fase actual anteriores en `timelineBackups`. Antes de convertirse, el progreso se calcula según las fases antiguas completadas. Inicio muestra el progreso del proyecto del negocio actualizado más recientemente y una lista de los proyectos asignados, en ejecución o finalizados; si no hay proyectos muestra un estado vacío. El administrador crea proyectos desde Admin > Proyectos para clientes con negocio activo o asigna allí un negocio a proyectos antiguos. Las fotos se consultan por separado en Portafolio.

El aislamiento por negocio está preparado localmente y **aún no está desplegado**. Con las reglas propuestas, los proyectos y fotos antiguos sin negocio asignado no serán visibles para clientes. En Admin > Proyectos, un responsable debe confirmar el negocio para cada proyecto: la asignación también habilita sus fotos y vincula su reserva cuando exista. No se asigna automáticamente a partir del negocio actual del usuario, y la selección no se puede cambiar desde la app. Las reservas antiguas sin proyecto asociado permanecen inaccesibles para clientes hasta que se revisen y vinculen. Los proyectos manuales nuevos requieren que el cliente tenga un negocio activo asignado.

Las reglas de este cambio requieren que las escrituras de proyectos usen el nuevo formato. Al desplegarlas, las versiones antiguas de la app ya no podrán crear ni actualizar proyectos. La nueva app consulta proyectos por negocio y no es compatible con las reglas antiguas de lectura por usuario; coordina el despliegue de reglas y la distribución de la nueva versión. Esta etapa conserva los permisos administrativos existentes, incluidos los de responsables de proyectos autorizados.

Las reglas propuestas permiten crear solicitudes solo a clientes activos con negocio aprobado y activo; un cliente no puede cambiar la respuesta ni el importe. La solicitud se puede reintentar sin duplicarla en la misma instancia de la app si se interrumpe la confirmación, pero no existe una deduplicación global entre dispositivos o reinstalaciones.
Cada respuesta administrativa a una solicitud y cada selección o conversión de fases se guarda junto con una auditoría verificada por reglas en la misma transacción. Los registros nuevos de historial de fases se vinculan a esa transacción; esto no corrige todavía la auditoría de las demás operaciones administrativas.

Cloud Functions utiliza Admin SDK para checkout, webhooks y galerías. Estas funciones requieren Blaze y sus secretos para operar; el panel administrativo básico no depende de ellas.
El código de Functions se conserva para una posible integración futura: los métodos heredados de edición de fases rechazan proyectos con el nuevo formato para evitar desincronizar el porcentaje. Antes de activar Functions habría que adaptar y probar esos métodos y revisar nuevamente sus permisos.

## Requisitos de configuración

### 1. Firebase

La configuración Flutter disponible en este checkout solo cubre Android. **Authentication > Email/Password ya está habilitado** para este proyecto; crea tu cuenta desde la app con la dirección que será administradora. Crea/verifica Cloud Firestore antes de desplegar; su ubicación es irreversible. Las funciones están configuradas en `southamerica-east1`, una ubicación cercana a Colombia. Si el Firestore existente está en otra región, revisa `REGION` en `functions/src/index.ts` y la región de Functions en los repositorios Dart antes de desplegar.

Para usar otro proyecto o agregar plataformas, configura FlutterFire en la
terminal después de iniciar sesión en Firebase CLI. Reemplaza el identificador
y las plataformas según el proyecto que estés autorizado a utilizar:

```shell
firebase login
firebase projects:list
flutterfire configure --project=<id-del-proyecto> --platforms=android
```

Para el panel administrativo básico basta con Firebase Authentication y Cloud Firestore en Spark. Cloud Functions y Secret Manager requieren el plan Blaze; no se necesita Blaze para administrar servicios, perfiles y proyectos con Firestore Rules. No se requiere una clave privada de Firebase Admin en Flutter.

### 2. Mapa de ubicación

El mapa usa OpenStreetMap y no requiere una clave de Google Maps ni activar facturación. Requiere conexión a internet; el servicio público tiene capacidad limitada y no garantiza disponibilidad. Se muestran los créditos correspondientes y las imágenes se almacenan temporalmente en el dispositivo según las reglas del servidor.

Al abrir el mapa, el servidor puede recibir la dirección IP y la zona consultada. La ubicación actual necesita el permiso de ubicación “al usar la app”. La búsqueda explícita envía el texto y la IP al servidor público de demostración de [Photon](https://github.com/komoot/photon#demo-server), que puede limitar el uso y no garantiza disponibilidad ni resultados exactos. El cliente debe elegir un resultado y confirmar o ajustar el punto; si modifica el texto, el punto se borra para evitar una dirección inconsistente. Escribir una dirección sin buscar no requiere mapa ni permiso. El checkout con una dirección sin coordenadas requiere desplegar la versión actualizada de Cloud Functions.

### 3. Wompi

Usa inicialmente las credenciales de **pruebas** de tu cuenta Wompi. Configura los secretos desde una terminal local autenticada; Firebase CLI solicitará el valor. No los incluyas en Flutter, Git ni en el chat:

```shell
firebase functions:secrets:set WOMPI_PUBLIC_KEY
firebase functions:secrets:set WOMPI_INTEGRITY_SECRET
firebase functions:secrets:set WOMPI_EVENTS_SECRET
```

Configura en el Dashboard de Wompi el webhook `transaction.updated` con la URL HTTPS de la función `wompiWebhook` después del despliegue. El secreto de eventos es distinto al secreto de integridad y a la llave privada. Cambia a credenciales de producción solo después de probar todo el flujo en pruebas.

### 4. Cloudinary

Configura las credenciales del servidor como secretos de Functions:

```shell
firebase functions:secrets:set CLOUDINARY_CLOUD_NAME
firebase functions:secrets:set CLOUDINARY_API_KEY
firebase functions:secrets:set CLOUDINARY_API_SECRET
```

Desde el Dashboard de Cloudinary, sube cada entrega como recurso de tipo **authenticated** y añade la etiqueta `booking_<bookingId>` correspondiente al documento de reserva. La función solo consulta reservas pagadas del usuario autenticado y firma las URLs de entrega. Las URLs firmadas son credenciales portadoras: quien las reciba puede compartirlas; no tienen vencimiento en esta configuración. Para expiración temporal se requiere habilitar Cloudinary Token-based Access (función de pago).

### 5. Google Calendar con servidor externo (opcional)

Esta integración no está desplegada ni conectada automáticamente a ninguna cuenta. Usa Firebase Spark y un servidor Node.js externo con HTTPS; ese proveedor puede tener costos propios. El flujo manual consulta el calendario al entrar, al cambiar de mes, cada 30 segundos mientras se muestra el calendario y antes de enviar. Cualquier evento ocupado bloquea el día completo en horario de Colombia; los días ocupados aparecen en gris. La solicitud sigue pendiente hasta su aprobación. Al aprobar, el servidor vuelve a consultar disponibilidad y crea un evento privado de día completo sin datos del cliente. Las solicitudes aprobadas no pueden modificarse desde la app.

1. En Google Cloud habilita Google Calendar API y crea una cuenta de servicio en el proyecto de Firebase. Concédele únicamente los permisos necesarios para Firestore y para consultar usuarios de Firebase Authentication. Configura credenciales de aplicación para el servidor mediante un mecanismo seguro del proveedor; nunca las subas al repositorio ni las compartas por chat.
2. En la configuración de Google Calendar de la cuenta propietaria, comparte el calendario deseado con el correo de la cuenta de servicio y autoriza **hacer cambios en eventos**. Ajusta la zona horaria del calendario a `America/Bogota`. El ID del calendario se encuentra en su configuración; el servidor lo recibe mediante `GOOGLE_CALENDAR_ID`.
3. En el servidor con Node.js 22 o superior, instala con `npm ci` dentro de `calendar-server`, configura `GOOGLE_CLOUD_PROJECT`, `GOOGLE_CALENDAR_ID` y credenciales de aplicación de Google, y ejecuta `npm start`. Usa HTTPS público, protege las credenciales y restringe el acceso administrativo al servidor. El servidor comprueba tokens de Firebase y roles; los clientes solo reciben días ocupados, no detalles de eventos.
4. Prepara una versión de la app con `flutter build apk --dart-define=CALENDAR_SERVICE_URL=https://tu-servidor` (la URL debe ser HTTPS y no incluir rutas). La integración funciona con solicitudes manuales, no con el flujo heredado de Wompi. Antes de activar la integración, actualiza los clientes administrativos, revisa las solicitudes aprobadas previamente y agrega manualmente al calendario las fechas que deban seguir ocupadas.
5. Despliega las reglas actuales y, una vez comprobados el servidor y la versión nueva, crea desde Firebase Console el documento `settings/calendar` con el campo booleano `enabled: true`. Esto bloquea la edición directa de respuestas por clientes antiguos: deben actualizarse para responder desde el servidor. No habilites este ajuste antes de tener el servicio disponible. Para desactivarlo se necesita una revisión operativa y de seguridad.

La integración conserva en Firestore un bloqueo por día para evitar aprobaciones simultáneas desde la app. Si una aprobación falla durante la comunicación, el bloqueo puede permanecer por seguridad; reintenta la misma aprobación. Si el servidor se interrumpe durante el proceso o persiste un error, un administrador debe revisar la solicitud, el evento y el documento `calendarDays/<AAAA-MM-DD>` antes de corregirlo manualmente. Nunca borres un bloqueo sin comprobar que no existe una aprobación en curso o un evento creado. Los cambios manuales en Google Calendar y la creación de eventos desde la app no forman una transacción conjunta: una edición simultánea externa puede generar un cruce y requiere revisión. La consulta cada 30 segundos no equivale a notificaciones instantáneas.

## Ejecutar y desplegar

```shell
flutter pub get
flutter devices
flutter run -d <id-del-dispositivo-android>
```

Instala y valida las funciones:

```shell
cd functions
npm ci
npm run build
npm run lint
cd ..
```

Para habilitar el panel administrativo básico, despliega primero las reglas:

```shell
firebase deploy --only firestore:rules
```

Después inicia sesión en la app con la cuenta administradora inicial. En Firebase Console > Firestore Database > Datos, abre el documento `userProfiles/<UID>` (la app crea el perfil al registrarse/iniciar sesión) y cambia `role` (string) a `super_admin`, dejando `active` (boolean) en `true`. Guarda; la app abrirá el panel al actualizar el perfil. No asignes este rol a otra cuenta.

Solo si se autorizan Blaze y la facturación para activar checkout, webhooks y
galerías Cloudinary, configura los secretos y despliega Cloud Functions:

```shell
firebase deploy --only functions
```

Pruebas locales:

```shell
flutter analyze
flutter test
firebase emulators:exec --project demo-reflexcam --only firestore "node --test test/firestore_timeline_rules_test.js"
firebase emulators:exec --project demo-reflexcam --only firestore "node --test test/firestore_gallery_video_rules_test.js"
node --test video-server/test/worker.test.mjs
cd calendar-server
npm ci
npm test
```

Las pruebas de reglas usan el emulador local de Firestore, Firebase CLI, Java 21 o superior y Node.js 18 o superior; no modifican datos de producción. Las pruebas widget usan servicios falsos inyectados. No prueban cargos, autenticación remota, permisos reales de ubicación, mapas con tiles ni galerías Cloudinary. Esas comprobaciones requieren las credenciales y el despliegue del proyecto.
Las pruebas de reglas incluyen intentos de asignación de negocio y privilegios no autorizados, acceso entre negocios, reasignación de cuentas, proyectos antiguos, fotos y progreso. No sustituyen una prueba integral con cuentas reales ni verifican servicios externos.

## Limitaciones pendientes

- Firebase Flutter está configurado solo para Android hasta ejecutar FlutterFire CLI para iOS/Web.
- Los secretos de Wompi/Cloudinary no están en el repositorio y deben configurarse localmente.
- Cloud Functions no está desplegado porque el proyecto no tiene una cuenta de facturación vinculada. Checkout de Wompi, el webhook y la consulta de galerías no estarán disponibles hasta habilitar Blaze, configurar secretos y desplegar las funciones.
- El modo administrativo básico sí persiste en Firestore y está protegido por las reglas desplegadas. La administración de usuarios incluye los perfiles creados por la app; no puede enumerar directamente todas las cuentas de Firebase Authentication ni deshabilitarlas a nivel de Auth sin Cloud Functions. Desactivar un perfil bloquea el acceso a los datos de Reflexcam mediante reglas y evita el siguiente inicio de sesión desde esta app.
- Las reglas todavía no obligan a que todos los cambios administrativos creen una auditoría verificable. En las fases se exige el historial de la fase seleccionada, pero no se garantiza que un cliente administrativo alterado registre cada fase secundaria modificada. Estas limitaciones deben resolverse antes de considerar cerrada la auditoría de seguridad.
- Cloudinary consulta fotografías; la subida la realiza el equipo desde el Dashboard.
- Google Calendar requiere desplegar el servidor externo, compartir el calendario y activar la configuración descrita arriba. Sin estos pasos no hay disponibilidad real ni creación de eventos.
- Firebase App Check no está activado.
