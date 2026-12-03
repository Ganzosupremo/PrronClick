// SPDX-License-Identifier: GPL-3.0-or-later
// Follows the leader on the network and runs the latency calibration against
// its clicks, printing how late this PC sounds, RUNS times (default 3). With
// CODE set it syncs the way the app does then (Link off, our clock sync):
//   CODE=azul flutter test tool/calibrate_smoke_test.dart
// Needs the Windows debug build's engine DLL and a microphone.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:prronclick/engine.dart';
import 'package:prronclick/share.dart';

const dll = 'build/windows/x64/runner/Debug/prronclick_engine.dll';

void main() {
  test(
    'calibrate against the leader',
    () async {
      final env = Platform.environment;
      final code = env['CODE'] ?? '';
      final e = Engine(dll);
      expect(e.init(), isTrue);
      e.setLinkEnabled(code.isEmpty);
      final share = await ShareChannel.follower(
        e,
        port: sessionPort(code) + 1,
        ownSync: code.isNotEmpty,
      );
      int peers() => code.isEmpty ? e.numPeers() : share.peers;
      for (var i = 0; i < 100 && !(peers() > 0 && e.isPlaying()); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      for (var run = 0; run < int.parse(env['RUNS'] ?? '3'); run++) {
        await Future<void>.delayed(const Duration(seconds: 1));
        // ignore: avoid_print
        print(
          'code "$code" peers ${peers()} playing ${e.isPlaying()} '
          'tempo ${e.tempo().toStringAsFixed(1)} '
          'clock offset ${share.clock.offset}',
        );
        expect(e.calibrationStart(), isTrue, reason: 'mic');
        await Future<void>.delayed(const Duration(seconds: 8));
        // ignore: avoid_print
        print('late ${e.calibrationFinish().toStringAsFixed(1)} ms');
      }
      share.close();
      e.shutdown();
    },
    timeout: const Timeout(Duration(minutes: 3)),
    skip: File(dll).existsSync() ? false : 'no engine DLL',
  );
}
