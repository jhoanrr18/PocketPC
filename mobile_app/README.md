# Pocket PC Mobile

Aplicación Flutter para mostrar las estadísticas del PC en tiempo real y enviar
controles multimedia o solicitudes para abrir las aplicaciones permitidas.

## Ejecutar en Android

1. Inicia el agente en el PC desde la raíz del repositorio:

   ```powershell
   cd pc_agent
   uvicorn main:app --host 0.0.0.0 --port 8000
   ```

2. Conecta el teléfono y el PC a la misma red local.
3. Desde esta carpeta, ejecuta `flutter run`.
4. En la app, ingresa la IP local del PC y el puerto `8000`, por ejemplo
   `192.168.1.15:8000`, y toca **Conectar**.

El agente debe estar ejecutándose para usar las estadísticas y los controles.
