import 'package:flutter_test/flutter_test.dart';
import 'package:red_panda/logic/shared_text.dart';

// Same cases as tool/share_text_check/main.swift (the iOS twin).
void main() {
  const cases = <(String, String, List<String>)>[
    ('empty', '', []),
    ('whitespace only', '  \n\t \n ', []),
    ('single line', '  Buy milk  ', ['Buy milk']),
    ('one paragraph, several lines', 'Call the plumber\nabout the  leaking tap\ntomorrow',
        ['Call the plumber about the leaking tap tomorrow']),
    ('two paragraphs', 'Book flights\nfor June\n\nRenew passport', ['Book flights for June', 'Renew passport']),
    ('whitespace-only separator line', 'First thing\n   \t\nSecond thing', ['First thing', 'Second thing']),
    ('windows line endings', 'Line one\r\nstill one\r\n\r\nLine two\r\n', ['Line one still one', 'Line two']),
    ('markdown list', '- milk\n* eggs\n+ bread\n• butter\n  ◦ jam', ['milk', 'eggs', 'bread', 'butter', 'jam']),
    ('numbered list', '1. Wash car\n2) Mow lawn\n10. Fix bike', ['Wash car', 'Mow lawn', 'Fix bike']),
    ('checkbox list', '- [ ] pay rent\n- [x] call mum\n☐ water plants\n☑ feed cat\n✓ done thing\n[ ] bare box',
        ['pay rent', 'call mum', 'water plants', 'feed cat', 'done thing', 'bare box']),
    ('heading ending with colon', 'Shopping:\n- milk\n- eggs', ['milk', 'eggs']),
    ('preamble without colon', 'Weekend plans\n- hike\n- read', ['Weekend plans', 'hike', 'read']),
    ('bullets with continuation lines', "- buy a present\n  for Anna's birthday\n- send the card\nby Friday",
        ["buy a present for Anna's birthday", 'send the card by Friday']),
    ('mixed paragraphs and bullets', 'Call the bank\n\nGroceries:\n- apples\n- pears\n\nClean the garage',
        ['Call the bank', 'apples', 'pears', 'Clean the garage']),
    ('heading in its own paragraph', 'To do:\n\n– taxes\n— dentist', ['taxes', 'dentist']),
    ('not bullets: negative number, emphasis, decimals', '-5 degrees tonight\n*really* cold\n3.5 kg flour',
        ['-5 degrees tonight *really* cold 3.5 kg flour']),
    ('empty bullets dropped', '- \n- [ ]\n- real', ['real']),
    ('tabs and space runs collapsed', 'a\t\tb    c', ['a b c']),
  ];

  for (final (name, input, expected) in cases) {
    test(name, () => expect(SharedText.items(input), expected));
  }

  test('caps (100 items, 1000 chars)', () {
    final many = [for (var i = 1; i <= 150; i++) '- item $i'].join('\n');
    final capped = SharedText.items(many);
    expect(capped.length, 100);
    expect(capped.first, 'item 1');
    expect(SharedText.items('x' * 5000).single.length, 1000);
  });

  test('links', () {
    expect(SharedText.singleWebUrl(' https://example.com/a '), 'https://example.com/a');
    expect(SharedText.singleWebUrl('see https://example.com'), isNull);
    expect(SharedText.singleWebUrl('ftp://example.com'), isNull);
    expect(SharedText.linkItem('https://x.ch', 'Great\n  read'), 'Great read https://x.ch');
    expect(SharedText.linkItem('https://x.ch', 'https://x.ch'), 'https://x.ch');
    expect(SharedText.linkItem('https://x.ch', null), 'https://x.ch');
  });
}
