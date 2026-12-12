# Ágape

Aplicación Flutter para rescate y redistribución de excedentes alimentarios.

## Plataformas

- Android
- iOS
- Web

## Ejecutar

```bash
flutter pub get
flutter run -d chrome
```

Para probar la vista móvil web:

```text
http://localhost:8080/?mode=mobile
```

## Compilar APK Android en GitHub

El workflow **Build Android APK** compila la aplicación sin Android Studio.
Se ejecuta en cada push o pull request a `main`, o manualmente desde
**Actions → Build Android APK → Run workflow**.

Al terminar correctamente, descarga el artefacto **agape-android-apk** desde
la ejecución del workflow y extrae `app-release.apk`. El APK de release se
firma con la clave de depuración configurada actualmente en Gradle; sirve para
instalar y probar, pero no es una firma de publicación para Google Play.

## Firebase

El proyecto utiliza Firebase Authentication y Cloud Firestore.

Antes de ejecutarlo en un equipo nuevo, configura FlutterFire con el proyecto correspondiente:

```bash
flutterfire configure
```

Configura Email/Password en Firebase Authentication y publica las reglas de
Firestore desde esta carpeta:

```bash
firebase deploy --only firestore:rules
```

El catálogo, las reservas y los reportes utilizan Firestore (`offers`,
`operations` y `reports`). No se cargan publicaciones de ejemplo; el catálogo
permanece vacío hasta que una cuenta verificada publique alimentos. El rol
**Usuario** puede publicar donaciones; Restaurante puede publicar venta o
donación y Banco de alimentos publica donaciones.

El acceso web normal es exclusivo para administradores y moderadores. Sus
roles deben asignarse de forma segura en Firebase Authentication (custom
claims); no se conceden desde el registro público. Las cuentas Usuario,
Restaurante y Banco de alimentos se registran desde la aplicación móvil.
Las cuentas heredadas `cliente` con correo verificado se activan al iniciar
sesión; Restaurante y Banco de alimentos siguen requiriendo aprobación.

En la consola web, administradores y moderadores pueden abrir **Vista previa**
desde el icono del ojo y cambiar entre Usuario, Restaurante y Banco de
alimentos. Esta vista es de solo lectura: no permite publicar, reservar,
reportar, confirmar entregas ni editar el perfil. No suplanta una cuenta real;
las operaciones de otros usuarios no se exponen. Para probar flujos completos
de escritura se deben usar cuentas reales de cada tipo.

No subir claves privadas de administradores ni archivos de cuentas de servicio.

### Primer administrador e invitaciones

El primer administrador se habilita una sola vez desde un equipo autorizado
con Application Default Credentials. La cuenta debe existir en Authentication,
tener el correo verificado y un perfil Usuario activo en Firestore. No guardes
ni subas claves de servicio al repositorio:

```bash
gcloud auth application-default login
cd functions
npm install
npm run bootstrap-admin -- correo@ejemplo.com --project agape-bb2de
```

Después, cierra sesión y vuelve a entrar en Ágape para que Firebase renueve los
claims. El script reserva el bootstrap y permite reanudarlo para la misma
cuenta si ocurre un fallo parcial; no permite elegir una segunda cuenta.

El panel web incluye **Cuentas institucionales** para que el administrador
revise solicitudes de Restaurante y Banco de alimentos. Puede aprobar
solicitudes con correo verificado o rechazarlas con un motivo, visible para el
titular en el siguiente intento de inicio de sesión. Firestore registra quién
resolvió la solicitud y cuándo. Los moderadores no pueden aprobar cuentas.

La interfaz de invitaciones a administradores/moderadores no está habilitada:
la asignación de esos roles sigue reservada a un entorno confiable y el código
de invitaciones con Cloud Functions requiere Blaze. El perfil de usuario no
permite aceptar invitaciones.

Para desplegar las reglas que protegen la aprobación, sin desplegar Functions:

```bash
firebase deploy --only firestore:rules
```

Las reglas se pueden verificar localmente con el emulador de Firestore:

```bash
cd functions
npm install
npm run test:rules
```

No se ejecutan ni despliegan Cloud Functions en este flujo.

### Publicaciones, mapas y mensajes

Al abrir una publicación se muestra su ficha completa, con galería de imágenes,
datos del alimento y un mapa de la zona aproximada del publicador. El mapa usa
teselas de OpenStreetMap y requiere Internet; la atribución se muestra en el
mapa. La ubicación es opcional: se puede elegir en el mapa o centrar con el
dispositivo, y se redondea antes de guardarse. Android/iOS solicitan permiso de
ubicación solo al elegir centrar con el dispositivo.

En el prototipo, las publicaciones muestran un placeholder de imagen; la carga
de imágenes queda desactivada. El peso aproximado es opcional; si se captura,
debe ser un valor numérico en kg.

Los usuarios públicos pueden iniciar una conversación con quien publicó un
alimento y continuarla desde la pestaña **Chats**. Los mensajes y la bandeja
usan Cloud Firestore; las reglas limitan cada conversación a la persona
interesada y al publicador, y la vista previa administrativa no permite leer
mensajes. Al reclamar una donación se crea la conversación junto con el retiro
y se abre automáticamente. Quien reclama recibe en el chat el código de seis
dígitos; quien publicó puede verificarlo desde ahí. Si coincide, el retiro se
marca como entregado y la publicación queda cerrada. Para que chat y ubicación
funcionen en Firebase, despliega las reglas actualizadas:

```bash
firebase deploy --only firestore:rules
```

El chat básico no requiere Cloud Functions ni una actualización a Blaze: en
Spark queda sujeto a las cuotas gratuitas vigentes de Firestore (incluidas las
lecturas, escrituras, almacenamiento y transferencia). Revisa las cuotas del
proyecto en Firebase; si se agotan, el servicio puede dejar de funcionar hasta
el siguiente ciclo. Los límites de Spark y las condiciones de Firebase pueden
cambiar.
