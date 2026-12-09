// OmniStudio's link to Omni Node on this device.
//
// Connection check: OmniHubClient.connection() ->
// GET 127.0.0.1:9100/api/v1/telemetry/node-health, with the token from
// "Omni Node > Connect apps" sent as "Authorization: Bearer <token>"
// (the Android node app requires it). The token itself is stored by
// main.dart in flutter_secure_storage; it never appears in logs or UI
// after it is pasted.

import 'package:flutter/material.dart';
import 'package:omni_core_ui/omni_core_ui.dart'
    show HubConnection, HubConnectionState;

/// Plain-words Node status for the header chip and connect sheet.
/// Never claims a connection that a check did not prove.
String nodeStatusWords({
  required bool checking,
  required HubConnection? connection,
  required bool hasToken,
}) {
  if (checking || connection == null) return 'Checking Node…';
  switch (connection.state) {
    case HubConnectionState.connected:
      final String? version = connection.status.version;
      return version == null || version.isEmpty
          ? 'Node connected'
          : 'Node connected (v$version)';
    case HubConnectionState.unauthorized:
      return hasToken
          ? 'Node refused the token'
          : 'Node needs a token';
    case HubConnectionState.forbidden:
      return 'Node refused this app (403)';
    case HubConnectionState.unreachable:
      return 'Node not running';
    case HubConnectionState.error:
      return 'Node check failed';
  }
}

/// True only when the last check actually reached the Node.
bool nodeIsConnected(HubConnection? connection) =>
    connection?.connected ?? false;

/// Sheet for pasting / replacing / clearing the Node token.
/// [onSave] and [onClear] persist the change, re-check the Node, and
/// return the plain-words result to show here.
class NodeConnectSheet extends StatefulWidget {
  const NodeConnectSheet({
    super.key,
    required this.statusWords,
    required this.hasToken,
    required this.onSave,
    required this.onClear,
  });

  final String statusWords;
  final bool hasToken;
  final Future<String> Function(String token) onSave;
  final Future<String> Function() onClear;

  @override
  State<NodeConnectSheet> createState() => _NodeConnectSheetState();
}

class _NodeConnectSheetState extends State<NodeConnectSheet> {
  final TextEditingController _tokenController = TextEditingController();
  bool _busy = false;
  String? _result;

  @override
  void dispose() {
    _tokenController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final String token = _tokenController.text.trim();
    if (token.isEmpty) {
      setState(() => _result = 'Paste the token first.');
      return;
    }
    setState(() {
      _busy = true;
      _result = null;
    });
    final String words = await widget.onSave(token);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _result = words;
      _tokenController.clear();
    });
  }

  Future<void> _clear() async {
    setState(() {
      _busy = true;
      _result = null;
    });
    final String words = await widget.onClear();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _result = words;
    });
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: 20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Connect to Omni Node',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(_result ?? widget.statusWords),
            const SizedBox(height: 16),
            TextField(
              controller: _tokenController,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                labelText: 'Node token',
                hintText: 'Paste token',
                helperText: 'From Omni Node > Connect apps',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: Text(_busy ? 'Checking…' : 'Save and check'),
            ),
            if (widget.hasToken)
              TextButton(
                onPressed: _busy ? null : _clear,
                child: const Text('Clear saved token'),
              ),
          ],
        ),
      ),
    );
  }
}
