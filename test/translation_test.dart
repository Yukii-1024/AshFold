import 'dart:convert';
import 'dart:io';

import 'package:ashfold/features/reader/text_map.dart';
import 'package:ashfold/features/translation/translator.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'loopback HTTP verifies request contract and rejects an empty response',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final inspect = server.first.then((request) async {
        final body = jsonDecode(await utf8.decoder.bind(request).join());
        request.response.headers.contentType = ContentType.json;
        request.response.write('{"choices":[]}');
        await request.response.close();
        expect(request.uri.path, '/v1/chat/completions');
        expect(request.headers.value('Authorization'), 'Bearer ephemeral-test');
        expect(body['model'], 'local');
        expect(jsonDecode(body['messages'][1]['content']), {
          'target': 'signal',
          'sentence': 'The signal is weak.',
        });
      });
      final config = Translator(
        'http://127.0.0.1:${server.port}/v1/',
        'ephemeral-test',
        'local',
      );
      await expectLater(
        config.translate(
          const Passage('signal', 'The signal is weak.', []),
          CancelToken(),
        ),
        throwsA(Failure.response),
      );
      await inspect;
    },
  );
  test('parses valid OpenAI-compatible chat completion response', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.first.then((request) async {
      await request.drain<void>();
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'choices': [
            {
              'message': {'content': '  /ˈsɪɡnəl/ n. 信号；此处指光学信号  '},
            },
          ],
        }),
      );
      await request.response.close();
    });
    final config = Translator(
      'http://127.0.0.1:${server.port}/v1',
      'ephemeral-test',
      'local',
    );
    final answer = await config.translate(
      const Passage('signal', 'Optical signals reveal structure.', []),
      CancelToken(),
    );
    expect(answer.contextual, '/ˈsɪɡnəl/ n. 信号；此处指光学信号');
    expect(answer.ipa, isEmpty);
  });
  test('parses structured JSON, fenced JSON and plain-text fallback', () {
    // Exactly the shape a real model returned on the tablet.
    final word = Translation.parse(
      '{"target":"广泛的","ipa":"/ˈwaɪdspred/","part_of_speech":"形容词",'
      '"basic_meaning":"分布广泛的；普遍的",'
      '"contextual_meaning":"（在工业界）被广泛采用的"}',
    );
    expect(word.ipa, '/ˈwaɪdspred/');
    expect(word.partOfSpeech, '形容词');
    expect(word.basic, '分布广泛的；普遍的');
    expect(word.contextual, '（在工业界）被广泛采用的');
    final fenced = Translation.parse(
      '```json\n{"contextual_meaning":"短语释义"}\n```',
    );
    expect(fenced.contextual, '短语释义');
    expect(fenced.ipa, isEmpty);
    final plain = Translation.parse('  直接返回的文字  ');
    expect(plain.contextual, '直接返回的文字');
    final broken = Translation.parse('{"ipa": ');
    expect(broken.contextual, '{"ipa":');
  });
  test('refuses insecure remote hosts and oversized targets', () async {
    expect(const Translator('http://example.org', '', 'model').valid, isFalse);
    await expectLater(
      const Translator(
        'https://example.org/v1',
        '',
        'model',
      ).translate(Passage('word ' * 200, '', []), CancelToken()),
      throwsA(Failure.tooLong),
    );
  });
}
