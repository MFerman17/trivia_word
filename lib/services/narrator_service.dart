import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/l10n.dart';
import '../models/chapter_story.dart';
import 'audio_service.dart';

/// NARRADOR: lee en voz alta las historias de los capítulos y los mundos.
///
/// Usa la mejor voz disponible, en este orden:
///   1. Una GRABACIÓN en assets/audio/voice/IDIOMA/story_M_C.mp3
///      (M = mundo, C = capítulo; por ejemplo voice/es/story_1_3.mp3).
///      Es la opción buena: una voz con emoción y misterio de verdad.
///   2. Si no hay grabación, la VOZ DEL TELÉFONO (texto a voz de Android),
///      con la mejor voz instalada y leída frase a frase. Funciona sin
///      archivos, aunque una grabación siempre suena mejor.
///
/// Mientras habla, la música baja de volumen. Se calla al cerrar la
/// historia, si el jugador silencia los efectos o apaga el narrador en
/// Ajustes.
class NarratorService {
  NarratorService._();

  static const _key = 'narrator_on';

  /// Interruptor de Ajustes ("Voz del narrador").
  static bool enabled = true;

  static final AudioPlayer _voice = AudioPlayer();
  static FlutterTts? _tts;
  static bool _listening = false;

  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      enabled = prefs.getBool(_key) ?? true;
    } catch (_) {}
    // Que la voz suene encima de la música sin pausarla (en Android cada
    // reproductor "pide el turno" del audio si no se le dice lo contrario).
    if (!kIsWeb) {
      try {
        await _voice.setAudioContext(AudioService.effectsContext);
      } catch (_) {}
    }
    // Si el jugador silencia el juego mientras habla, se calla.
    AudioService.mutedNotifier.addListener(() {
      if (AudioService.mutedNotifier.value) stop();
    });
  }

  static Future<void> setEnabled(bool value) async {
    enabled = value;
    if (!value) await stop();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, value);
    } catch (_) {}
  }

  static String get _lang => L10n.current.localeName.startsWith('en') ? 'en' : 'es';

  /// Nombre del archivo grabado de una historia (dentro de assets/audio/).
  static String recordingFor(int world, int chapter, String lang) =>
      'voice/$lang/story_${world}_$chapter.mp3';

  /// Lee la historia que aparece al terminar el capítulo [chapter] del
  /// mundo [world].
  static Future<void> tellStory(int world, int chapter, ChapterStory story) async {
    if (!enabled || !AudioService.sfxOn) return;
    await stop();
    _listenOnce();
    await AudioService.duckMusic(true);
    final file = recordingFor(world, chapter, _lang);
    try {
      if (AudioService.hasAudio(file)) {
        await _voice.play(AssetSource('audio/$file'), volume: AudioService.sfxVolume);
      } else {
        await _speak(story);
      }
    } catch (e) {
      debugPrint('Narrador: no se pudo leer la historia: $e');
      await AudioService.duckMusic(false);
    }
  }

  /// Voz del teléfono, configurada para sonar lo más natural posible:
  /// - Motor de Google si el teléfono lo tiene (en muchos móviles, por
  ///   ejemplo Samsung, viene otro motor por defecto que suena peor).
  /// - La voz de MÁS CALIDAD instalada para el idioma (las "neuronales").
  /// - Tono normal. Antes se bajaba a 0,8 para dar misterio, pero cambiar
  ///   el tono es justo lo que más robótica hace sonar una voz sintética.
  /// - Velocidad algo pausada y una frase cada vez, con un silencio entre
  ///   frases, como lee un narrador.
  static Future<void> _speak(ChapterStory story) async {
    final tts = await _prepareTts();
    final text = '${story.heading}. ${story.destination}. ${story.narrative} ${story.objective}';
    final sentences = text
        .replaceAll('…', '.')
        .split(RegExp(r'(?<=[.!?¡¿])\s+'))
        .map((s) => s.trim())
        .where((s) => s.replaceAll(RegExp(r'[.!?…\s]'), '').isNotEmpty)
        .toList();
    final session = ++_session;
    for (final sentence in sentences) {
      if (session != _session) return; // se cerró la historia o se silenció
      await tts.speak(sentence);
      if (session != _session) return;
      await Future<void>.delayed(const Duration(milliseconds: 350));
    }
    if (session == _session) await AudioService.duckMusic(false);
  }

  /// Cada lectura tiene un número; al parar se cambia y la lectura en curso
  /// deja de decir frases.
  static int _session = 0;
  static bool _ttsReady = false;
  static String? _ttsLang;

  static Future<FlutterTts> _prepareTts() async {
    final tts = _tts ??= FlutterTts();
    if (_ttsReady && _ttsLang == _lang) return tts;
    final locale = _lang == 'en' ? 'en-GB' : 'es-ES';
    if (!kIsWeb) {
      try {
        final engines = List<String>.from(await tts.getEngines as List? ?? const []);
        const google = 'com.google.android.tts';
        if (engines.contains(google)) await tts.setEngine(google);
      } catch (_) {}
    }
    await tts.setLanguage(locale);
    try {
      final best = _bestVoice(await tts.getVoices as List? ?? const [], locale);
      if (best != null) await tts.setVoice(best);
    } catch (e) {
      debugPrint('Narrador: no se pudo elegir voz: $e');
    }
    // En Android 0,5 es la velocidad normal; en el navegador, 1,0.
    await tts.setSpeechRate(kIsWeb ? 0.9 : 0.46);
    await tts.setPitch(1.0);
    await tts.setVolume(AudioService.sfxVolume);
    // Espera a que termine cada frase antes de decir la siguiente.
    await tts.awaitSpeakCompletion(true);
    _ttsReady = true;
    _ttsLang = _lang;
    return tts;
  }

  /// La voz instalada de más calidad para el idioma. Si hay empate, una que
  /// no necesite internet (así no se corta si no hay conexión).
  static Map<String, String>? _bestVoice(List voices, String locale) {
    final lang = locale.substring(0, 2).toLowerCase();
    int quality(Map v) {
      final q = '${v['quality'] ?? ''}'.toLowerCase();
      final n = int.tryParse(q);
      if (n != null) return n;
      if (q.contains('very high')) return 500;
      if (q.contains('high')) return 400;
      if (q.contains('normal')) return 300;
      return 200;
    }
    bool offline(Map v) {
      final net = '${v['network_required'] ?? ''}'.toLowerCase();
      final name = '${v['name'] ?? ''}'.toLowerCase();
      return net != '1' && net != 'true' && !name.contains('network');
    }
    int score(Map v) {
      final loc = '${v['locale'] ?? ''}'.toLowerCase().replaceAll('_', '-');
      var s = quality(v) * 10;
      if (loc == locale.toLowerCase()) s += 5; // mismo país (es-ES, en-GB)
      if (offline(v)) s += 2;
      return s;
    }
    final candidates = [
      for (final v in voices)
        if (v is Map &&
            '${v['locale'] ?? ''}'.toLowerCase().startsWith(lang) &&
            v['name'] != null)
          v,
    ];
    if (candidates.isEmpty) return null;
    candidates.sort((a, b) => score(b).compareTo(score(a)));
    final v = candidates.first;
    return {'name': '${v['name']}', 'locale': '${v['locale']}'};
  }

  /// Al terminar de hablar (grabación o voz del teléfono), la música vuelve
  /// a su volumen.
  static void _listenOnce() {
    if (_listening) return;
    _listening = true;
    _voice.onPlayerComplete.listen((_) => AudioService.duckMusic(false));
    final tts = _tts ??= FlutterTts();
    tts.setCancelHandler(() => AudioService.duckMusic(false));
    tts.setErrorHandler((_) => AudioService.duckMusic(false));
  }

  static Future<void> stop() async {
    _session++;
    try {
      await _voice.stop();
    } catch (_) {}
    try {
      await _tts?.stop();
    } catch (_) {}
    await AudioService.duckMusic(false);
  }
}
