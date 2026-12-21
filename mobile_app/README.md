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
La API no ofrece una terminal remota ni ejecuta comandos arbitrarios.
El catálogo dinámico solo admite ejecutables `.exe`; no acepta scripts `.bat`,
`.ps1`, `.py` ni comandos de shell. Las acciones de apagado y reinicio se
programan con 30 segundos de espera para permitir cancelarlas.
