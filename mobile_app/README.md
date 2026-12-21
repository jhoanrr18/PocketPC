# Pocket PC Mobile

Aplicación Flutter para mostrar las estadísticas del PC en tiempo real y enviar
controles multimedia o solicitudes para abrir las aplicaciones permitidas.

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
4. En la app, ingresa la IP local del PC, el puerto `8000` y el token; luego
   toca **Conectar**.

El agente debe estar ejecutándose para usar las estadísticas y los controles.
La API no ofrece una terminal remota ni ejecuta comandos arbitrarios.
El catálogo dinámico solo admite ejecutables `.exe`; no acepta scripts `.bat`,
`.ps1`, `.py` ni comandos de shell. Las acciones de apagado y reinicio se
programan con 30 segundos de espera para permitir cancelarlas.
