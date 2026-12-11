// Reuse the tested app core without changing either standalone NWC deployment.
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const root = path.resolve(__dirname, '..');
const app = path.resolve(process.argv[2] || path.join(root, '../prototypes/nwc_player_lab'));
const web = path.resolve(process.argv[3] || path.join(root, '../nwc-web-usage/.sites-checkout'));
const target = path.join(root, 'packages/nwc_player_lab');
const oldMain = fs.readFileSync(path.join(target, 'lib/main.dart'), 'utf8');
const exampleStart = oldMain.indexOf('  Future<void> loadWebExample()');
const exampleEnd = oldMain.indexOf('  Future<void> showScoreReadError(', exampleStart);
assert(exampleStart >= 0 && exampleEnd > exampleStart, 'Keep AST example loader');
const example = oldMain.slice(exampleStart, exampleEnd);
for (const name of ['lib', 'third_party/dart_melty_soundfont', 'assets/reference_tones', 'assets/licenses', 'l10n.yaml']) {
  fs.cpSync(path.join(app, name), path.join(target, name), {recursive:true});
}
fs.copyFileSync(path.join(app, 'pubspec.yaml'), path.join(target, 'pubspec.yaml'));
let main = fs.readFileSync(path.join(target, 'lib/main.dart'), 'utf8');
function replace(from, to) { assert(main.includes(from), from); main = main.replace(from, to); }
replace("import 'live_player.dart';", "import 'live_player.dart' if (dart.library.js_interop) 'web_live_player.dart';");
replace('  Future<void> showScoreReadError(', example + '  Future<void> showScoreReadError(');
replace('                onFolder:', '                onExample: kIsWeb ? loadWebExample : null,\n                onFolder:');
replace('    this.onFolder,', '    this.onFolder,\n    this.onExample,');
replace('  final VoidCallback? onFolder;', '  final VoidCallback? onFolder;\n  final VoidCallback? onExample;');
replace('                          if (onFolder != null) ...[', `                          if (onExample != null) ...[
                            const SizedBox(height: 8),
                            TextButton.icon(
                              onPressed: busy ? null : onExample,
                              icon: const Icon(Icons.music_note_outlined),
                              label: const Text('예제 악보 열기'),
                            ),
                          ],
                          if (onFolder != null) ...[`);
replace('    bar = loopValue(playbackStartController, bar);', '    livePlayer.prepareGesture();\n    bar = loopValue(playbackStartController, bar);');
replace('    var from = loopValue(loopStartController, 1);', '    livePlayer.prepareGesture();\n    var from = loopValue(loopStartController, 1);');
fs.writeFileSync(path.join(target, 'lib/main.dart'), main);
let live = fs.readFileSync(path.join(target, 'lib/live_player.dart'), 'utf8');
live = live.replace('class LivePlayer {', 'class LivePlayer {\n  // The HTML media adapter primes synchronously on a user gesture.\n  void prepareGesture() {}');
fs.writeFileSync(path.join(target, 'lib/live_player.dart'), live);
for (const file of ['web_live_player.dart', 'score_media_wav.dart']) {
  fs.copyFileSync(path.join(web, 'packages/nwc_player_lab/lib', file), path.join(target, 'lib', file));
}
let adapter = fs.readFileSync(path.join(target, 'lib/web_live_player.dart'), 'utf8');
adapter = adapter.replace("import 'web_usage.dart';", '// AST keeps its existing host-level access logging; no standalone NWC collector.');
adapter = adapter.replace(/usageTransport\([^;]+\);/g, '').replaceAll('onTransportChanged', 'onStateChanged');
adapter = adapter.replace(/\s*if \(playing\)\s*\r?\n/g, '\n');
adapter = adapter.replace('  void prepareGesture()', '  Future<void> recoverOutput() async {\n    await _longScore?.recoverOutput();\n  }\n\n  void prepareGesture()');
adapter = adapter.replace('      player.onProgress =', '      player.onStateChanged = () {\n        if (request != _generation) return;\n        playing = player.playing; paused = player.paused;\n        onStateChanged?.call();\n      };\n      player.onProgress =');
fs.writeFileSync(path.join(target, 'lib/web_live_player.dart'), adapter);
let media = fs.readFileSync(path.join(web, 'web/score-media.js'), 'utf8');
media = media.replace(/^.*const sampleUsage.*\r?\n/m, '').replace(/^.*const trackUsage.*\r?\n/m, '');
media = media.replace(/sampleUsage\([^;]+\);/g, '').replace(/trackUsage\([^;]+\);/g, '');
media = media.replace(/\s*if \(name === 'seeked'\)\s*\r?\n/g, '\n');
media = media.replace(/audio.addEventListener\('seeking', \(\) => \{ if \(url\)\s*\}\);/g, '');
media = media.replace(/if \(url\)\s*\r?\n\s*if \(url && audio.error/g, 'if (url && audio.error');
media = media.replace(/\s*if \(name === '(?:playing|pause)'\) \{\s*\}/g, '');
media = media.replace(/\s*if \(url\) \{\s*\}/g, '');
media = media.replace(/\s*audio.addEventListener\('waiting', \(\) => \{\s*\}\);/g, '');
media = media.replaceAll('icons/player.png', 'icons/Icon-192.png');
media = media.replace(/[ \t]+$/gm, '');
fs.writeFileSync(path.join(root, 'web/score-media.js'), media);
const tests = ['audio_voice_transition', 'reference_tone', 'reference_tone_button', 'reference_tone_label',
  'reference_tone_release', 'reference_tone_integration', 'free_score_tools', 'landscape_playback',
  'live_player_lifecycle', 'live_score', 'repeat_plan', 'transpose', 'pitch_pipe_tonic',
  'flow_tempo_layout', 'multiverse_staff_layout', 'score_mapping', 'release_file_input',
  'score_file_input', 'written_duration', 'playback_controls', 'playback_bar_label'];
for (const name of tests.map(n => n + '_test.dart').concat(['silent_reference_tone.dart'])) {
  fs.mkdirSync(path.join(target, 'test'), {recursive:true});
  let test = fs.readFileSync(path.join(app, 'test', name), 'utf8');
  test = test.replaceAll("'assets/", "'packages/nwc_player_lab/assets/")
    .replaceAll("'test/fixtures/", "'packages/nwc_player_lab/test/fixtures/")
    .replaceAll("'dist/", "'verification/");
  if (name === 'score_mapping_test.dart') {
    test = test.replace('void main() {', `void main() {
  if (!File('packages/nwc_player_lab/test/fixtures/sample.nwc').existsSync() ||
      !File('packages/nwc_player_lab/test/fixtures/disney.nwc').existsSync()) {
    test('local score corpus', () {}, skip: 'Private regression scores are not published.');
    return;
  }`);
  }
  fs.writeFileSync(path.join(target, 'test', name), test);
}
fs.cpSync(path.join(app, 'test/fixtures'), path.join(target, 'test/fixtures'), {recursive:true});
console.log('Synchronized NWC 1.0.20 common core, browser media adapter and AST example; host app untouched.');
