# Pocket PC

Aplicación para supervisar y controlar un PC desde un dispositivo Android.

## Descargar APK (Android)

[Descargar Pocket PC para Android](https://github.com/jhoanrr18/PocketPC/releases/latest/download/PocketPC-android.apk)

El enlace siempre apunta al APK publicado en el Release más reciente.

## Administración desde PC

En pantallas de 900 px o más, Ajustes muestra el centro de administración con
secciones para páginas, estilos, métricas, conexión, accesibilidad y sistema.
El agente expone estos endpoints protegidos con el encabezado `X-Token`:

- `GET /system/network`: IPv4 local, puerto del agente y estado de Tailscale.
- `GET /system/ping`: respuesta mínima autenticada para medir el RTT del agente.
- `GET /system/pairing-qr`: imagen PNG del QR de emparejamiento.
- `POST /system/open-scripts`: abre `pc_agent/scripts` en el Explorador de
  Windows; devuelve un error controlado si la carpeta o la función no están
  disponibles.

Los paneles de OBS Studio, Discord, Steam y webhooks son indicadores pendientes:
no activan funciones hasta que el agente incorpore sus conectores.
