// SPDX-License-Identifier: GPL-3.0-or-later
// Leads from this PC for SECONDS (default 60) at 120 BPM, out loud, so a
// phone can follow and calibrate against it. With CODE set it leads the way
// the app does then (Link off, our own sync):
//   CODE=azul flutter test tool/lead_smoke_test.dart
// Needs the Windows debug build's engine DLL.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:prronclick/engine.dart';
import 'package:prronclick/share.dart';

const dll = 'build/windows/x64/runner/Debug/prronclick_engine.dll';

void main() {
  test(
    'lead',
    () async {
      final env = Platform.environment;
      final code = env['CODE'] ?? '';
      final e = Engine(dll);
      expect(e.init(), isTrue);
      e.setLinkEnabled(code.isEmpty);
      final share = await ShareChannel.leader(
        e,
        port: sessionPort(code) + 1,
        ownSync: code.isNotEmpty,
      );
      e.setPlaying(true);
      final seconds = int.parse(env['SECONDS'] ?? '60');
      for (var s = 0; s < seconds; s += 5) {
        await Future<void>.delayed(const Duration(seconds: 5));
        final peers = code.isEmpty ? e.numPeers() : share.peers;
        // ignore: avoid_print
        print(
          'code "$code" ${s + 5}s peers $peers beat ${e.beat().toStringAsFixed(2)}',
        );
      }
      e.setPlaying(false);
      // Followers hear the stop before the channel closes.
      await Future<void>.delayed(const Duration(seconds: 1));
      share.close();
      e.shutdown();
    },
    timeout: const Timeout(Duration(minutes: 10)),
    skip: File(dll).existsSync() ? false : 'no engine DLL',
  );
}
