# Pocket PC Mobile

Aplicación Flutter para mostrar las estadísticas del PC en tiempo real y enviar
controles multimedia o solicitudes para abrir las aplicaciones permitidas. La
navegación usa una barra inferior en teléfonos y una barra lateral en pantallas
anchas; incluye Dashboard, Lanzador, Multimedia, Energía y Ajustes.

## Ejecutar en Android

1. Instala las dependencias e inicia el agente desde la carpeta del PC:

   ```powershell
   cd pc_agent
   python -m pip install -r requirements.txt
   uvicorn main:app --host 0.0.0.0 --port 8000
   ```

   En el primer inicio se genera `pc_agent/config.json` con un token aleatorio.
   En una terminal interactiva, el agente muestra un QR por cada IPv4 local;
   escanéalo desde Pocket PC. El QR contiene el token: compártelo solo con tus
   dispositivos de confianza.
2. Conecta el teléfono y el PC a la misma red local.
3. Desde esta carpeta, ejecuta `flutter run`.
4. En la app, toca **Escanear QR**. Se guardarán la IP, el puerto y el token, y
   la app intentará conectarse automáticamente. También puedes ingresar esos
   datos manualmente y tocar **Conectar**.
5. Usa **Lanzador** para abrir/agregar ejecutables `.exe`, **Multimedia** para
   los controles de reproducción y **Energía** para bloquear, suspender,
   reiniciar o apagar el PC. Reinicio y apagado requieren confirmación.

El agente debe estar ejecutándose para usar las estadísticas y los controles.
La IP y el puerto se guardan en `shared_preferences`; el token se guarda cifrado
con `flutter_secure_storage` y las instalaciones previas migran el token al
cargar la conexión. Apagado y reinicio solicitan autenticación local cuando el
dispositivo la admite; si no hay credenciales locales, se conserva la
confirmación de la app.
El Dashboard mantiene una gráfica en vivo de los últimos 60 segundos de CPU y
RAM.
La API no ofrece una terminal remota ni acepta comandos o argumentos libres.
El catálogo descubre ejecutables `.exe` de accesos directos del menú Inicio.
También permite scripts `.py`, `.bat` y `.ps1` solo desde `pc_agent/scripts/`;
agregarlos desde el selector requiere aprobación explícita. Los scripts se
ejecutan sin argumentos, y el backend rechaza rutas fuera de esa carpeta.
Las acciones de apagado y reinicio se programan con 30 segundos de espera para
permitir cancelarlas.

## Vista previa en Flutter Web

Inicia el agente como arriba y, desde esta carpeta, ejecuta:

```powershell
flutter run -d web-server --web-hostname 0.0.0.0 --web-port 8080
```

Abre `http://<IPv4-local-del-PC>:8080` en un dispositivo conectado a la misma
red. El agente permite solicitudes HTTP solo desde `localhost` y direcciones
IPv4 privadas en el puerto 8080. El WebSocket comprueba el origen del navegador
y autentica con el token en un subprotocolo, no en la URL.

En Web, ingresa manualmente la dirección y el token. El escaneo por cámara
requiere un contexto seguro, no disponible normalmente al abrir una dirección
HTTP de la red local. El token de Web se conserva solo en memoria y debe
ingresarse de nuevo tras recargar la página. La vista previa Web no ofrece
autenticación biométrica; utiliza la app Android para esas funciones.

## Empaquetar el agente para Windows

Desde `pc_agent`, ejecuta:

```powershell
.\build.ps1
```

El script crea un entorno virtual aislado e instala las dependencias de
compilación.
El ejecutable se genera en `pc_agent/dist/PocketPCAgent.exe`. Al abrirlo se
mantiene una ventana de consola para mostrar el QR y los registros. La primera
ejecución crea `config.json` y `apps.json` junto al ejecutable; conserva ambos
archivos en una carpeta con permisos de escritura y no compartas `config.json`,
porque contiene el token de acceso. El icono de Pocket PC aparece en la bandeja
del sistema: desde su menú puedes mostrar u ocultar la consola, abrir la carpeta
de scripts junto al ejecutable y salir para detener el agente. En modo
desarrollo, `python main.py` inicia también el icono; `uvicorn main:app` sigue
disponible para ejecutar solo la API desde una terminal.
Los scripts aprobados deben copiarse a `pc_agent/scripts/` en modo desarrollo
o a `dist/scripts/` junto al `.exe` empaquetado.
