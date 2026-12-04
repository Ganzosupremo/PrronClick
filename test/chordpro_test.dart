// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:prronclick/chordpro.dart';
import 'package:prronclick/library.dart';
import 'package:prronclick/setlist.dart';
import 'package:prronclick/song.dart';

const bikina = '''
{title: La Bikina}
{key: Am}
{tempo: 96}
{time: 6/8}
{duration: 3:40}
{meta: nota Entra la batería sola}

{comment: Intro - 4 compases}
{start_of_verse}
[Am]Solitaria camina la bi[E7]kina
{end_of_verse}
''';

void main() {
  test('reads a song: fields from directives, the rest is lyrics', () {
    final s = parseChordPro(bikina).single;
    expect((s.name, s.key, s.bpm, s.meter), ('La Bikina', 'Am', 96, '6/8'));
    expect((s.durationSeconds, s.note), (220, 'Entra la batería sola'));
    expect(s.lyrics, startsWith('{comment: Intro'));
    expect(s.lyrics, endsWith('{end_of_verse}'));
    expect(s.lyrics, contains('[Am]Solitaria'));
  });

  test('writes what it reads, several songs per file', () {
    final other = Song(
      id: 'x',
      name: 'Vals',
      author: 'Los Panchos',
      bpm: 140,
      beatsPerBar: 3,
      sections: [
        Section(name: 'Intro; lenta', bars: 4),
        Section(name: 'Coro', bars: 8, bpm: 150, beatsPerBar: 6, beatUnit: 8),
        Section(name: 'Final', bars: 2, bpm: 70),
      ],
    );
    other.sections[0].name = 'Intro, lenta'; // ';' separates the fields
    final first = parseChordPro(bikina).single;
    final back = parseChordPro(toChordPro([first, other]));
    expect(back, hasLength(2));
    expect(back[0].toJson()..remove('id'), first.toJson()..remove('id'));
    expect(back[1].toJson()..remove('id'), other.toJson()..remove('id'));
    expect(back[0].id, isNot(back[1].id));
  });

  test('lenient: plain text, odd values, seconds, empty file', () {
    final plain = parseChordPro('﻿Hola\r\nmundo\n', fallbackName: 'Mi');
    expect((plain.single.name, plain.single.lyrics), ('Mi', 'Hola\nmundo'));
    expect((plain.single.bpm, plain.single.meter), (120, '4/4'));

    final odd = parseChordPro(
      '{t: X}\n{tempo: 999}\n{time: 7/5}\n{duration: 90}\n{meta: artist Yo}\n'
      '{time: rápido}\n{time: 99999999999999999999/4}\n'
      '{meta: seccion A; 2; 99999999999999999999/4}',
    ).single;
    expect((odd.bpm, odd.meter, odd.durationSeconds), (300, '7/4', 90));
    expect(odd.note, isNull);
    expect(odd.sections.single.beatsPerBar, isNull);
    // What it does not understand stays in the text instead of vanishing.
    expect(
      odd.lyrics,
      '{meta: artist Yo}\n{time: rápido}\n{time: 99999999999999999999/4}',
    );

    expect(parseChordPro('  \n\n'), isEmpty);
    expect(
      parseChordPro('{t: A}\n{new_song}\n{new_song}\n{t: B}'),
      hasLength(2),
    );
  });

  test('files in UTF-16, UTF-8 and Latin-1 all decode', () {
    const text = '{title: Canción}\nño';
    Uint8List utf16(Endian e) {
      final units = [0xFEFF, ...text.codeUnits];
      final data = ByteData(units.length * 2);
      for (final (i, u) in units.indexed) {
        data.setUint16(i * 2, u, e);
      }
      return data.buffer.asUint8List();
    }

    expect(decodeText(utf16(Endian.little)), text);
    expect(decodeText(utf16(Endian.big)), text);
    expect(decodeText(utf8.encode(text)), text);
    expect(decodeText(latin1.encode(text)), text);
    expect(decodeText(Uint8List(0)), '');
    final song = parseChordPro(decodeText(utf16(Endian.little))).single;
    expect((song.name, song.lyrics), ('Canción', 'ño'));
  });

  test('sections: tempo and meter fall back to the song; length adds up', () {
    final song = parseChordPro(
      '{t: S}\n{tempo: 120}\n{time: 4/4}\n{duration: 9:00}\n'
      '{meta: seccion Verso; 8}\n{meta: Sección Coro; 4; 6/8; 180}\n'
      '{meta: seccion Rota}\n{meta: seccion ; 4}',
    ).single;
    expect([for (final s in song.sections) s.name], ['Verso', 'Coro']);
    expect((song.bpmAt(0), song.beatsAt(0), song.unitAt(0)), (120, 4, 4));
    expect((song.bpmAt(1), song.beatsAt(1), song.unitAt(1)), (180, 6, 8));
    expect((song.bpmAt(5), song.beatsAt(5), song.unitAt(5)), (120, 4, 4));
    // 32 beats at 120 + 24 at 180, not the 9:00 typed in.
    expect(song.lengthSeconds, 24);
    expect(song.summary, contains('0:24'));
    // What was not a section stays in the text.
    expect(song.lyrics, '{meta: seccion Rota}\n{meta: seccion ; 4}');
    // A copy does not share its sections with the original.
    final copy = Song(id: 'c', name: '', bpm: 1, beatsPerBar: 1)
      ..copyFrom(song);
    copy.sections[0].bars = 99;
    expect(song.sections[0].bars, 8);
    expect(Song.fromJson(song.toJson())!.toJson(), song.toJson());
  });

  test('accents: written as symbols, read back; wrong length is dropped', () {
    final song = Song(id: 'a', name: 'A', bpm: 100, beatsPerBar: 4)
      ..accents = [accentNormal, accentStrong, accentMedium, accentSilent];
    final text = toChordPro([song]);
    expect(text, contains('{meta: acentos . > - x}'));
    expect(parseChordPro(text).single.accents, song.accents);
    expect(Song.fromJson(song.toJson())!.accents, song.accents);
    // Three accents in 4/4, an unknown symbol: automatic accents instead.
    expect(
      parseChordPro('{t: B}\n{time: 4/4}\n{meta: accents > . .}')
          .single
          .accents,
      isNull,
    );
    final odd = parseChordPro('{t: C}\n{meta: acentos > ? . .}').single;
    expect((odd.accents, odd.lyrics), (null, '{meta: acentos > ? . .}'));
    expect(defaultAccents(6, 8), [0, 2, 2, 1, 2, 2]);
    expect(accentBits([accentNormal, accentSilent]), 2 | 3 << 2);
  });

  test('importing a song again updates ours and keeps its id', () {
    final ours = Song(id: 'mine', name: 'La bikina', bpm: 80, beatsPerBar: 4);
    final lib = Library(songs: [ours]);
    final merged = lib.mergeSong(parseChordPro(bikina).single);
    expect(lib.songs.single, same(ours));
    expect((merged.id, merged.bpm, merged.key), ('mine', 96, 'Am'));
  });

  test('a setlist travels with its songs and maps onto ours by name', () {
    final a = Song(id: 'a', name: 'Uno', bpm: 100, beatsPerBar: 4, key: 'G');
    final b = Song(id: 'b', name: 'Dos', bpm: 90, beatsPerBar: 7, beatUnit: 8);
    final theirs = Library(
      songs: [a, b],
      setlists: [
        Setlist(id: 's', name: 'Bolo', songIds: ['b', 'a', 'b'], pauseBars: 1),
      ],
    );
    final file = theirs.exportSetlist(theirs.setlists.single);

    final mine = Library(
      songs: [Song(id: 'z', name: 'uno', bpm: 50, beatsPerBar: 3)],
    );
    final got = mine.importSetlist(file)!;
    expect(got.songIds, ['b', 'z', 'b']); // "Uno" is our "uno"
    expect(got.pauseBars, 1);
    expect(
      [for (final s in mine.songs) (s.id, s.bpm, s.meter)],
      [('z', 100.0, '4/4'), ('b', 90.0, '7/8')],
    );

    // Again, after they changed it: ours is updated, not duplicated.
    theirs.setlists.single
      ..name = 'Bolo 2'
      ..songIds.removeLast();
    final again = mine.importSetlist(theirs.exportSetlist(theirs.setlists[0]));
    expect(again, same(got));
    expect(got.name, 'Bolo 2');
    expect(got.songIds, ['b', 'z']);
    expect(mine.setlists, hasLength(1));

    expect(mine.importSetlist({'songs': []}), isNull);
    expect(mine.importSetlist('hola'), isNull);
  });

  test('plain lyrics with section names become ChordPro sections', () {
    const plain =
        'Intro:\nla la\n\nVerse 1\n[Am]lyrics del verso\n\n'
        'Pre-Chorus\nsube\nCoro\nlyrics del coro\nSolo tú\n\nPuente\nfin';
    expect(
      lyricsToChordPro(plain),
      '{start_of_intro: Intro}\nla la\n{end_of_intro}\n\n'
      '{start_of_verse: Verse 1}\n[Am]lyrics del verso\n{end_of_verse}\n\n'
      '{start_of_pre_chorus: Pre-Chorus}\nsube\n{end_of_pre_chorus}\n'
      '{start_of_chorus: Coro}\nlyrics del coro\nSolo tú\n{end_of_chorus}\n\n'
      '{start_of_bridge: Puente}\nfin\n{end_of_bridge}',
    );
    // Imported as a file: the sections stay in the song's lyrics.
    final song = parseChordPro(lyricsToChordPro('Verso\nhola\n')).single;
    expect(song.lyrics, '{start_of_verse: Verso}\nhola\n{end_of_verse}');
  });

  test('ChordPro and lyrics without headings are left as they were', () {
    expect(lyricsToChordPro(bikina), bikina);
    const noHeadings = 'Coro de ángeles\nsolo una línea\n';
    expect(lyricsToChordPro(noHeadings), noHeadings);
  });
}
