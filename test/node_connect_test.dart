import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omni_core_ui/omni_core_ui.dart'
    show HubConnection, HubConnectionState, HubStatus;
import 'package:omnistudio/node_connect.dart';

void main() {
  group('nodeStatusWords', () {
    test('checking and no result yet', () {
      expect(
        nodeStatusWords(checking: true, connection: null, hasToken: false),
        'Checking Node…',
      );
      expect(
        nodeStatusWords(checking: false, connection: null, hasToken: true),
        'Checking Node…',
      );
    });

    test('connected shows daemon version when known', () {
      const HubConnection c = HubConnection(
        HubConnectionState.connected,
        status: HubStatus(online: true, peers: 1, version: '8.33.6'),
      );
      expect(
        nodeStatusWords(checking: false, connection: c, hasToken: true),
        'Node connected (v8.33.6)',
      );
      expect(nodeIsConnected(c), isTrue);
    });

    test('unauthorized distinguishes missing vs refused token', () {
      const HubConnection c = HubConnection(HubConnectionState.unauthorized);
      expect(
        nodeStatusWords(checking: false, connection: c, hasToken: false),
        'Node needs a token',
      );
      expect(
        nodeStatusWords(checking: false, connection: c, hasToken: true),
        'Node refused the token',
      );
    });

    test('unreachable and error are plain, never success', () {
      expect(
        nodeStatusWords(
          checking: false,
          connection: const HubConnection(HubConnectionState.unreachable),
          hasToken: true,
        ),
        'Node not running',
      );
      expect(
        nodeStatusWords(
          checking: false,
          connection: const HubConnection(HubConnectionState.error),
          hasToken: true,
        ),
        'Node check failed',
      );
      expect(nodeIsConnected(null), isFalse);
    });
  });

  testWidgets('connect sheet saves a pasted token and shows result',
      (WidgetTester tester) async {
    String? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NodeConnectSheet(
            statusWords: 'Node needs a token',
            hasToken: false,
            onSave: (String token) async {
              saved = token;
              return 'Node connected (v8.33.6)';
            },
            onClear: () async => 'Node needs a token',
          ),
        ),
      ),
    );

    expect(find.text('Connect to Omni Node'), findsOneWidget);
    expect(find.text('From Omni Node > Connect apps'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '  pasted-token  ');
    await tester.tap(find.text('Save and check'));
    await tester.pumpAndSettle();

    expect(saved, 'pasted-token');
    expect(find.text('Node connected (v8.33.6)'), findsOneWidget);
  });
}
