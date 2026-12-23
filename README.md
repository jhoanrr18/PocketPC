<p align="center">
  <img src="assets/logo.png" alt="Pocket PC Logo" width="140" />
</p>

# Pocket PC

Aplicación para supervisar y controlar un PC desde un dispositivo Android.

## Descargas (GitHub Releases)

- **Android (APK):** [Descargar PocketPC-android.apk](https://github.com/jhoanrr18/PocketPC/releases/latest/download/PocketPC-android.apk)
- **Windows x64 (Instalador):** [Descargar PocketPC-Setup.exe](https://github.com/jhoanrr18/PocketPC/releases/latest/download/PocketPC-Setup.exe) (cuando esté publicado en Releases)

También puedes entrar siempre a la [página del Release más reciente](https://github.com/jhoanrr18/PocketPC/releases/latest) para descargar ambos archivos juntos (`PocketPC-android.apk` y `PocketPC-Setup.exe`).

## Compilar instalador de Windows fácilmente

Desde la raíz del proyecto en PowerShell, ejecuta:

```powershell
.\scripts\compilar_pc.ps1
```

El script:

1. Compila `pc_agent/` con PyInstaller (incluyendo el ícono y logo oficial para la bandeja del sistema).
2. Compila `desktop_app/` (`npm run build` + `electron-builder` NSIS con asistente limpio, acceso directo en el Escritorio y Menú Inicio).
3. Deja el instalador listo en `release\PocketPC-Setup.exe` y abre la carpeta automáticamente en el Explorador de Windows.

El instalador incluye `PocketPCAgent.exe` como recurso integrado y **lo inicia automáticamente** al abrir Pocket PC, por lo que no necesitas ejecutar dos programas por separado.

## Centro de administración para Windows x64

Al instalar `PocketPC-Setup.exe`, abre el acceso directo **Pocket PC** desde el Escritorio o el Menú Inicio. La app arranca y conecta automáticamente con su agente integrado en `127.0.0.1` (puerto `8000` por defecto). Si ya tienes un agente externo ejecutándose, también puedes elegir su `config.json` en la pantalla de conexión. Mantén privados tanto ese archivo como el QR.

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
