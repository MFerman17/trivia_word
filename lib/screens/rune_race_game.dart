import 'dart:convert';
import 'dart:ui' as ui;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../models/player_profile.dart';
import '../models/rune_race.dart';
import '../services/audio_service.dart';
import '../services/locale_service.dart';
import '../services/save_service.dart';
import '../widgets/game_3d.dart';
import '../widgets/player_avatar.dart';

class RuneRaceGame extends StatefulWidget {
  const RuneRaceGame({super.key, this.onFinished, this.world = 1});
  final ValueChanged<bool>? onFinished;
  final int world;
  @override
  State<RuneRaceGame> createState() => _RuneRaceGameState();
}

class _RuneRaceGameState extends State<RuneRaceGame>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Ticker ticker;
  Duration? previous;
  ui.Image? texture;
  RuneRace? race;
  List<RuneWord>? words;
  PlayerProfile? profile;
  bool paused = false, failed = false;
  bool get en => LocaleService.languageCode == 'en';
  String tr(String es, String english) => en ? english : es;
  bool get practice => widget.onFinished == null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ticker = createTicker(_tick);
    _load();
  }

  Future<void> _load() async {
    try {
      final lang = en ? 'en' : 'es';
      final raw = await rootBundle.loadString('assets/minigames/scramble_$lang.json');
      final data = jsonDecode(raw)['words'] as List;
      final list = data.map((e) => RuneWord(e['word'] as String, e['hint'] as String)).toList();
      final player = await SaveService.loadPlayerData();
      final bytes = await rootBundle.load('assets/images/rune_path.png');
      final codec = await ui.instantiateImageCodec(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes), targetWidth: 768);
      final frame = await codec.getNextFrame();
      codec.dispose();
      if (!mounted) {
        frame.image.dispose();
        return;
      }
      texture = frame.image;
      if (mounted) setState(() { words = list; profile = player; failed = list.length < 3; });
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ticker.dispose();
    texture?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && ticker.isActive) _pause(true);
  }

  void _pause(bool value) {
    previous = null;
    setState(() => paused = value);
    if (value) {
      ticker.stop();
    } else {
      ticker.start();
    }
  }

  void _start(bool expert) {
    previous = null;
    setState(() { race = RuneRace(words!, expert: expert); paused = false; });
    ticker.start();
  }

  void _tick(Duration now) {
    final dt = (now - (previous ?? now)).inMicroseconds / 1000000;
    previous = now;
    final r = race!;
    final result = r.step(math.min(.08, dt));
    if (result == true) AudioService.playSuccess();
    if (result == false) AudioService.playWrong();
    setState(() {});
    if (r.ended) {
      ticker.stop();
      if (practice) {
        if (r.won) {
          AudioService.playVictorySound();
        } else {
          AudioService.playDefeatSound();
        }
      } else {
        widget.onFinished!(r.won);
      }
    }
  }

  Widget action(String name, VoidCallback tap, [Color color = WM.cyan]) =>
      Pressable3D(onTap: tap, color: color, height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: FittedBox(child: OutlinedGameText(name, size: 19)));

  @override
  Widget build(BuildContext context) {
    if (failed) return Center(child: Text(tr('No se pudo cargar la carrera.', 'Race unavailable.')));
    if (words == null) return const Center(child: CircularProgressIndicator());
    final r = race;
    if (r == null || paused || r.ended) {
      final done = r?.ended ?? false;
      return Center(child: SingleChildScrollView(padding: const EdgeInsets.all(18),
        child: Panel3D(accent: WM.gold, child: Column(mainAxisSize: MainAxisSize.min, children: [
          Image.asset('assets/images/rune_kart.png', height: 118, cacheWidth: 384),
          if (done) OutlinedGameText(r!.won ? tr('¡Victoria!', 'Victory!') : tr('¡Te atrapó!', 'Caught!'), size: 25),
          Text(done ? '${r!.score} pts · ${r.current.text}' : paused ? tr('En pausa', 'Paused') :
            tr('Toca una letra para elegir carril. Completa tres palabras antes de que el dragón te alcance. Tres aciertos seguidos activan el turbo.',
               'Tap a letter to choose a lane. Finish three words before the dragon catches you. Three hits in a row activate turbo.'),
            textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 16)),
          const SizedBox(height: 12),
          if (paused) action(tr('Continuar','Resume'), () => _pause(false))
          else if (done && !practice) const CircularProgressIndicator()
          else ...[
            action(tr('Guiado · palabra visible','Guided · visible word'), () => _start(false)),
            const SizedBox(height: 10),
            action(tr('Experto · solo pista','Expert · clue only'), () => _start(true), WM.violet),
          ],
          const SizedBox(height: 12),
          Text(practice ? tr('Práctica libre · sin premios','Practice · no rewards') :
            tr('Cuenta como el intento diario del portal.','Uses this portal’s daily attempt.'),
            textAlign: TextAlign.center, style: const TextStyle(color: WM.gold)),
        ]))));
    }
    return Column(children: [
      Row(children: [
        PlayerAvatar(profile: profile!, radius: 19),
        Expanded(child: Column(children: [
          Text('${r.lap+1}/3   ·   ${r.score} pts   ·   ×${r.streak}   ·   ${r.lead.ceil()} m',
            style: const TextStyle(color: WM.bone, fontWeight: FontWeight.bold)),
          LinearProgressIndicator(value: r.lead/100, color: WM.cyan, backgroundColor: Colors.redAccent),
        ])),
        IconButton(onPressed: () => _pause(true), icon: const Icon(Icons.pause_circle, color: WM.gold)),
      ]),
      SizedBox(height: 38, child: FittedBox(child: Row(children: [
        for(int i=0;i<r.current.text.length;i++)
          Text(' ${r.expert && i >= r.position ? '_' : r.current.text[i]} ',
            style: TextStyle(fontSize: 27, fontWeight: FontWeight.w900,
              color: i < r.position ? WM.cyan : i == r.position ? WM.gold : WM.bone)),
      ]))),
      SizedBox(height: 38, child: Center(child: Text(r.current.hint, textAlign: TextAlign.center,
        maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white)))),
      Expanded(child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth, h = box.maxHeight;
        final scale = .56 + .44*r.progress;
        final y = h*(.15+.43*r.progress);
        final car = math.min(w*.30,h*.32);
        final tile = math.min(w*.29*scale,h*.22);
        final x = w*(r.lane+.5)/3;
        final center = w/2+(r.lane-1)*w*scale/3;
        final theme = profile!.avatarFrameId;
        final tint = theme == 'magma' ? Colors.deepOrangeAccent :
          theme == 'bosque' ? WM.green : WM.cyan;
        final bg = ['Bosque','Cavernas','Islas','Volcan','maps/Desierto','maps/Glaciar'][widget.world-1];
        return ClipRRect(borderRadius: BorderRadius.circular(16), child: Stack(children: [
          Positioned.fill(child: Image.asset('assets/images/${bg}_1.webp', fit: BoxFit.cover,
            errorBuilder: (_, error, stack) => Image.asset('assets/images/bg_landscape.webp',fit:BoxFit.cover))),
          Positioned.fill(child: CustomPaint(painter: _Road(r.distance,x,center,y,tint,texture))),
          Positioned(right: 4, top: 3, width: math.min(w*.16,h*.15), height: h*.14,
            child: IgnorePointer(child:Image.asset('assets/images/dragon.webp',cacheWidth:144))),
          Positioned(left:x-car/2,bottom:0,width:car,height:car,
            child: Image.asset('assets/images/rune_kart.png',cacheWidth:384)),
          for(int i=0;i<3;i++)
            Positioned(left:w/2+(i-1)*w*scale/3-tile/2,top:y-tile/2,width:tile,height:tile,
              child: Listener(behavior:HitTestBehavior.opaque,
                onPointerDown: (_) => setState(() => r.select(i)),
                child: DecoratedBox(decoration:BoxDecoration(
                  color:i==r.lane ? WM.cyan : WM.panelBottom,
                  borderRadius: BorderRadius.circular(13),
                  border:Border.all(width:3,color:i==r.lane?Colors.white:WM.gold),
                  boxShadow: [BoxShadow(color:i==r.lane?WM.cyan:Colors.black54,blurRadius:12)]),
                  child:Center(child:Text(r.letters[i],style:TextStyle(fontSize:tile*.58,
                    fontWeight:FontWeight.w900,color:i==r.lane?WM.outline:WM.bone)))))),
          if (r.feedback>0 || r.boost>0) Align(alignment: Alignment.topCenter,
            child: IgnorePointer(child:ColoredBox(color:WM.outline,child:Text(
              r.feedback>0 ? (r.picked==r.expected?' ✓ ${r.picked} ':' ${r.picked} ✗ → ${r.expected} ') : ' TURBO ',
              style:const TextStyle(color:WM.gold,fontSize:18,fontWeight:FontWeight.bold))))),
        ]));
      })),
      Padding(padding:const EdgeInsets.symmetric(vertical:10),child:Row(children:[
        for(int i=0;i<3;i++) Expanded(child: Padding(padding:const EdgeInsets.symmetric(horizontal:4),
          child:Listener(onPointerDown: (_) => setState(() => r.select(i)),
            child:Semantics(button:true,selected:r.lane==i,onTap:()=>setState(()=>r.select(i)),
              child:Panel3D(accent:r.lane==i?WM.cyan:WM.violet,glow:r.lane == i ? .9 : 0,
              padding:const EdgeInsets.all(8),child:Center(child:OutlinedGameText(r.letters[i],size:25))))))),
      ])),
    ]);
  }
}

class _Road extends CustomPainter {
  const _Road(this.distance,this.x,this.center,this.y,this.tint,this.texture);
  final ui.Image? texture;
  final double distance,x,center,y;
  final Color tint;
  @override
  void paint(Canvas canvas, Size size) {
    final w=size.width,h=size.height;
    final image = texture;
    final paint = Paint()..filterQuality = FilterQuality.low;
    double half(double t) => w*(.105+.595*t);
    double sample(double t) {
      final v = distance*.047+.54/(.25+t);
      return 1.0-(1.0-v%2).abs();
    }
    if (image != null) {
      const rows = 155;
      final iw=image.width.toDouble(), ih=image.height.toDouble();
      for(int i=0;i<rows;i++){
        final a=i/rows,b=(i+1)/rows;
        final u=sample(a),v=sample(b);
        final radius=half(b);
        final src=Rect.fromLTWH(0,math.min(u,v)*ih,iw,math.max(.1,(v-u).abs()*ih));
        final dst=Rect.fromLTWH(w/2-radius,h*(.05+.95*a),radius*2,h*.95/rows+.4);
        paint.color=Colors.white.withValues(alpha: math.min(1.0,a*12));
        if (v < u) {
          canvas.save();
          canvas.translate(0, dst.top + dst.bottom);
          canvas.scale(1, -1);
        }
        canvas.drawImageRect(image,src,dst,paint);
        if (v < u) canvas.restore();
      }
    }
    final lantern=Paint();
    for(final side in [-1,1]){
      for(int i=0;i<5;i++){
        final phase=((i+distance*.17)%5)/5;
        final t=phase*phase;
        if(t<.025) continue;
        final offset=Offset(w/2+side*(half(t)+3),h*(.05+.95*t));
        canvas.save();
        canvas.translate(offset.dx,offset.dy);
        canvas.scale((.19+1.25*t)*w/400);
        const wood=Color(0xFF542E18);
        canvas.drawRect(const Rect.fromLTWH(-3,-34,6,34),lantern..color=wood);
        canvas.drawCircle(const Offset(0,-26),38,Paint()..shader=const RadialGradient(
          colors:[Color(0xFFFFCE53),Color(0x00FFAA20)],
        ).createShader(const Rect.fromLTWH(-38,-64,76,76)));
        canvas.drawRect(const Rect.fromLTWH(-10,-36,20,20),lantern..color=wood);
        canvas.drawRect(const Rect.fromLTWH(-8,-35,16,16),lantern..color=WM.gold);
        canvas.drawRect(const Rect.fromLTWH(-4,-34,8,14),lantern..color=const Color(0xFFFFF3A0));
        canvas.drawPath(Path()..moveTo(-13,-36)..lineTo(0,-48)..lineTo(13,-36)..close(),lantern..color=wood);
        canvas.restore();
      }
    }
    for(final width in [13.0,3.0]){
      canvas.drawLine(Offset(x,h*.87),Offset(center,y),Paint()
        ..color=tint.withValues(alpha:width == 3 ? 1.0 : .32)..strokeWidth=width);
    }
  }
  @override
  bool shouldRepaint(_Road old)=>true;
}
