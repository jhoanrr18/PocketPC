# Pocket PC

Aplicación para supervisar y controlar un PC desde un dispositivo Android.

## Descargar APK (Android)

[Descargar Pocket PC para Android](https://github.com/jhoanrr18/PocketPC/releases/latest/download/PocketPC-android.apk)

El enlace siempre apunta al APK publicado en el Release más reciente.

## Centro de administración para Windows x64

Inicia `pc_agent` y abre `PocketPCAdmin.exe` con su carpeta completa. Si no detecta el agente, elige su `config.json` en la pantalla de conexión. El administrador recuerda la ruta y usa el token desde Electron para conectar con 127.0.0.1 y el puerto configurado (8000 por defecto). Mantén privados tanto ese archivo como el QR.

Para compilar desde `desktop_app` con Node.js 24, ejecuta `npm ci` y después `npm run package`. El resultado queda en `release/PocketPCAdmin-win32-x64`. Usa `npm start` para desarrollo o `npm run build` para compilar la interfaz.

La barra superior cuenta sesiones Android activas en `/ws/stats`. Actualiza tanto el agente como la aplicación móvil para que el indicador reconozca el teléfono. No hay un registro persistente de dispositivos vinculados. El inicio con Windows se aplica al administrador.

Las paletas nuevas se aplican al seleccionarlas en Estilos y Colores. Se respetan los colores guardados anteriormente. Discord, Steam y OBS se pueden agregar como atajos del lanzador. Los controles internos y webhooks requieren conectores adicionales en el agente.

## Administración desde Flutter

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
