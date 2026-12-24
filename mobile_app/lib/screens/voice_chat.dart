import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:record/record.dart';

import '../core/services/api_service.dart';

Uint8List voiceWav(Uint8List pcm) {
  final bytes = Uint8List(44 + pcm.length);
  final header = ByteData.sublistView(bytes);
  void word(int i, int v) => header.setUint16(i, v, Endian.little);
  void number(int i, int v) => header.setUint32(i, v, Endian.little);
  bytes.setAll(0, 'RIFF'.codeUnits);
  number(4, 36 + pcm.length);
  bytes.setAll(8, 'WAVEfmt '.codeUnits);
  number(16, 16);
  word(20, 1);
  word(22, 1);
  number(24, 16000);
  number(28, 32000);
  word(32, 2);
  word(34, 16);
  bytes.setAll(36, 'data'.codeUnits);
  number(40, pcm.length);
  bytes.setAll(44, pcm);
  return bytes;
}

class _Line {
  _Line(this.text, {this.user = false, this.status, this.action});
  final String text;
  final bool user;
  final DateTime time = DateTime.now();
  String? status;
  String? action;
}

class VoiceChat extends StatefulWidget {
  const VoiceChat({super.key, required this.api, required this.active});
  final ApiService Function() api;
  final bool active;
  @override
  State<VoiceChat> createState() => _VoiceState();
}

class _VoiceState extends State<VoiceChat> {
  final lines = <_Line>[];
  final field = TextEditingController();
  AudioRecorder? mic;
  Timer? limit;
  bool held = false, recording = false, busy = false;
  Future<Uint8List>? samples;
  int session = 0;
  @override
  void didUpdateWidget(VoiceChat oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.active && oldWidget.active) {
      session++;
      held = false;
      busy = false;
      if (recording) {
        limit?.cancel();
        recording = false;
        unawaited(mic?.cancel());
      }
      for (final line in lines.where((l) => l.action != null)) {
        line.action = null;
        line.status = 'Cancelado';
      }
    }
  }

  @override
  void dispose() {
    session++;
    held = false;
    limit?.cancel();
    field.dispose();
    unawaited(mic?.dispose());
    super.dispose();
  }

  void add(_Line line) {
    setState(() {
      lines.insert(0, line);
      if (lines.length > 100) lines.removeLast();
    });
  }

  Future<void> send(String phrase) async {
    if (busy || recording || !widget.active || phrase.trim().isEmpty) return;
    final id = session;
    field.clear();
    busy = true;
    add(_Line(phrase.trim(), user: true));
    try {
      final reply = await widget.api().module('/mobile/command', {
        'transcript': phrase.trim(),
        'system': true,
        'media': true,
        'launcher': true,
      });
      if (!mounted || session != id) return;
      final pending = reply['requires_confirmation'] == true;
      final action = reply['action'];
      if (pending &&
          !const ['shutdown', 'restart', 'logout'].contains(action)) {
        throw const ApiException('Acción desconocida. No se ejecutó.');
      }
      add(
        _Line(
          reply['message'] ?? 'Orden recibida',
          status: pending ? 'Requiere confirmación' : 'Ejecutado',
          action: pending ? action : null,
        ),
      );
    } catch (e) {
      if (mounted && session == id) add(_Line('$e', status: 'Error'));
    } finally {
      if (mounted && session == id) setState(() => busy = false);
    }
  }

  Future<void> choose(_Line line, bool yes) async {
    if (line.action == null || busy || !widget.active) return;
    final action = line.action!;
    setState(() {
      line.action = null;
      line.status = yes ? 'Enviando…' : 'Cancelado';
      busy = yes;
    });
    if (!yes) return;
    try {
      await widget.api().sendPower(action);
      line.status = action == 'logout'
          ? 'Ejecutado'
          : 'Ejecutado · programado en 30 s';
    } catch (e) {
      line.status = 'Error';
      if (mounted) add(_Line('$e'));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> begin() async {
    if (busy || recording || !widget.active) return;
    final id = session;
    held = true;
    setState(() => busy = true);
    try {
      final recorder = mic ??= AudioRecorder();
      if (!await recorder.hasPermission()) {
        throw const ApiException('Permite el micrófono para dictar.');
      }
      if (!held || !mounted || session != id) return;
      final stream = await recorder.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: 16000,
          numChannels: 1,
        ),
      );
      if (!held || !mounted || session != id) {
        await recorder.cancel();
        return;
      }
      samples = stream
          .fold<BytesBuilder>(
            BytesBuilder(),
            (buffer, chunk) => buffer..add(chunk),
          )
          .then((b) => b.takeBytes(), onError: (_) => Uint8List(0));
      recording = true;
      unawaited(HapticFeedback.mediumImpact());
      limit = Timer(const Duration(seconds: 30), finish);
    } catch (e) {
      if (mounted && session == id) add(_Line('$e', status: 'Error'));
    } finally {
      if (mounted && session == id) setState(() => busy = false);
    }
  }

  Future<void> finish({bool cancel = false}) async {
    held = false;
    if (!recording) return;
    final id = session;
    limit?.cancel();
    setState(() {
      recording = false;
      busy = true;
    });
    unawaited(HapticFeedback.lightImpact());
    try {
      await mic!.stop();
      if (cancel || session != id) return;
      final pcm = await samples!.timeout(const Duration(seconds: 3));
      if (session != id) return;
      if (pcm.length < 6400) {
        throw const ApiException('Mantén pulsado mientras hablas.');
      }
      final phrase = await widget.api().transcribe(voiceWav(pcm));
      if (!mounted || session != id) return;
      busy = false;
      await send(phrase);
    } catch (e) {
      if (mounted && session == id) add(_Line('$e', status: 'Error'));
    } finally {
      if (mounted && session == id) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final enabled = widget.active && !busy && !recording;
    return SafeArea(
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.graphic_eq),
            title: const Text('Asistente de Voz IA'),
            subtitle: Text(
              !widget.active
                  ? 'Conecta el PC desde Ajustes'
                  : recording
                  ? 'Grabando · suelta para enviar'
                  : busy
                  ? 'Procesando…'
                  : 'Mantén pulsado el micrófono para hablar',
            ),
          ),
          if (busy || recording)
            LinearProgressIndicator(
              color: recording ? colors.error : colors.primary,
            ),
          Expanded(
            child: lines.isEmpty
                ? const Center(
                    child: Card(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: Text(
                          'Prueba con «Abre Calculadora»,\n«Sube el volumen» o «Uso de RAM».',
                        ),
                      ),
                    ),
                  )
                : ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.all(12),
                    itemCount: lines.length,
                    itemBuilder: (context, i) {
                      final line = lines[i];
                      return Align(
                        alignment: line.user
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: .86,
                          child: Card(
                            color: line.user
                                ? colors.primaryContainer
                                : colors.surface,
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    line.user ? 'Tú' : 'Pocket PC',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: line.user
                                          ? colors.onPrimaryContainer
                                          : colors.onSurfaceVariant,
                                    ),
                                  ),
                                  Text(
                                    line.text,
                                    style: TextStyle(
                                      color: line.user
                                          ? colors.onPrimaryContainer
                                          : colors.onSurface,
                                    ),
                                  ),
                                  Wrap(
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    spacing: 10,
                                    children: [
                                      Text(
                                        TimeOfDay.fromDateTime(line.time)
                                            .format(context),
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: line.user
                                              ? colors.onPrimaryContainer
                                              : colors.onSurfaceVariant,
                                        ),
                                      ),
                                      if (line.status != null)
                                        Chip(
                                          label: Text(line.status!),
                                          visualDensity: VisualDensity.compact,
                                        ),
                                    ],
                                  ),
                                  if (line.action != null)
                                    Wrap(
                                      children: [
                                        FilledButton(
                                          onPressed: enabled
                                              ? () => choose(line, true)
                                              : null,
                                          child: const Text('Confirmar'),
                                        ),
                                        TextButton(
                                          onPressed: enabled
                                              ? () => choose(line, false)
                                              : null,
                                          child: const Text('Cancelar'),
                                        ),
                                      ],
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: field,
                    enabled: enabled,
                    onSubmitted: send,
                    textInputAction: TextInputAction.send,
                    decoration: InputDecoration(
                      hintText: 'Escribe una orden',
                      suffixIcon: IconButton(
                        tooltip: 'Enviar',
                        onPressed: enabled ? () => send(field.text) : null,
                        icon: const Icon(Icons.send),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Semantics(
                  label: 'Mantener pulsado para hablar',
                  button: true,
                  child: GestureDetector(
                    onLongPressStart: (_) => begin(),
                    onLongPressEnd: (_) => finish(),
                    onLongPressCancel: () => finish(cancel: true),
                    child: CircleAvatar(
                      radius: 28,
                      backgroundColor: recording
                          ? colors.error
                          : colors.primary,
                      child: Icon(
                        recording ? Icons.graphic_eq : Icons.mic,
                        color: colors.onPrimary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
