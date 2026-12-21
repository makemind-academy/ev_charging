import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:mcp_server/mcp_server.dart';

import 'serve_bundle.dart';

/// charge_server — charging sessions on a two-connector car charger.
///
/// A charging session is billed for energy, and the only honest measure of
/// energy is the charger's own meter: the session reads the connector's meter
/// when it starts and again when it ends, and bills the difference — not the
/// minutes, and not what the car asked for. A driver who unplugs early ends
/// the session on what the car actually got; a connector that is already
/// charging cannot start a second session. The charger is `../charger/charger`,
/// a C stand-in — there is no hardware. The screen subscribes to
/// `charger://bay/4` and is told at every report.
void main(List<String> args) async {
  // Relative paths below are the server folder's, wherever the server is started from.
  Directory.current = File.fromUri(Platform.script).parent.parent;
  const config = McpServerConfig(
    name: 'EV Charging',
    version: '1.0.0',
    capabilities: ServerCapabilities(
      tools: ToolsCapability(listChanged: true),
      resources: ResourcesCapability(listChanged: true, subscribe: true),
    ),
  );
  final server = McpServer.createServer(config);
  final bay = ChargeServer(server);
  await bay.start('../charger/charger');
  bay.register();
  registerBundleUi(server, '../ev_charging.mbd');
  final transport = McpServer.createStdioTransport().get();
  server.connect(transport);
  // A stdio server lives as long as its client: when the client closes
  // the connection, the process ends with it.
  await transport.onClose;
  exit(0);
}

class Session {
  Session(this.id, this.connector, this.startWh);

  final String id;
  final String connector;
  final int startWh;
}

class ChargeServer {
  ChargeServer(this.server);

  final Server server;

  static const _uri = 'charger://bay/4';
  static const _centsPerKwh = 45;

  late Process _proc;
  final _wh = <String, int>{'A': 0, 'B': 0};
  final _state = <String, String>{'A': '?', 'B': '?'};
  final _open = <String, Session>{};
  final _bills = <String>[];
  var _next = 1;

  Future<void> start(String path) async {
    _proc = await Process.start(path, const []);
    final first = Completer<void>();
    _proc.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
      final m = jsonDecode(line) as Map;
      for (final c in ['A', 'B']) {
        final r = m[c] as Map;
        _wh[c] = (r['wh'] as num).toInt();
        _state[c] = r['state'] as String;
        // The charger saying the car left ends the session on what it got.
        if (_state[c] == 'unplugged' && _open.containsKey(c)) _close(c, 'unplugged by the driver');
      }
      if (!first.isCompleted) first.complete();
      server.notifyResourceUpdated(_uri);
    });
    await first.future;
  }

  String _money(int cents) => '\$${(cents / 100).toStringAsFixed(2)}';

  String _close(String c, String why) {
    final s = _open.remove(c)!;
    final wh = _wh[c]! - s.startWh;
    final cents = (wh * _centsPerKwh / 1000).round();
    final line = '${s.id} · connector $c · ${(wh / 1000).toStringAsFixed(2)} kWh · ${_money(cents)} · $why';
    _bills.add(line);
    return line;
  }

  Future<void> _inFlight = Future.value();

  Future<T> _oneAtATime<T>(Future<T> Function() run) {
    final next = _inFlight.then((_) => run());
    _inFlight = next.then((_) {}, onError: (_) {});
    return next;
  }

  Future<String> _startSession(String c) async {
    if (!_wh.containsKey(c)) return 'refused: no connector $c';
    // Busy is what the charger says, not what the server last asked for.
    if (_state[c] == 'charging' || _open.containsKey(c)) return 'refused: connector $c is already charging';
    final s = Session('S-${_next++}', c, _wh[c]!);
    _open[c] = s;
    _proc.stdin.writeln('start $c');
    await _proc.stdin.flush();
    return '${s.id} started on connector $c · meter at ${_wh[c]} Wh';
  }

  Future<String> _stopSession(String c) async {
    if (!_open.containsKey(c)) return 'refused: no session on connector $c';
    _proc.stdin.writeln('stop $c');
    await _proc.stdin.flush();
    return _close(c, 'stopped');
  }

  void register() {
    server.addResource(
      uri: _uri,
      name: 'Bay 4 charger',
      description: 'Connectors, meters, open sessions and bills',
      mimeType: 'application/json',
      handler: (uri, params) async => ReadResourceResult(contents: [
        ResourceContentInfo(uri: _uri, mimeType: 'application/json', text: jsonEncode(state())),
      ]),
    );
    server.addTool(
      name: 'bay.state',
      description: 'The charger, as the resource shows it',
      inputSchema: const {'type': 'object', 'properties': {}},
      handler: (args) async => CallToolResult(content: [TextContent(text: jsonEncode(state()))]),
    );
    for (final verb in ['start', 'stop']) {
      server.addTool(
        name: 'bay.$verb',
        description: '${verb == 'start' ? 'Start' : 'Stop'} a session on a connector',
        inputSchema: const {
          'type': 'object',
          'properties': {'connector': {'type': 'string', 'enum': ['A', 'B']}},
          'required': ['connector'],
        },
        handler: (args) async {
          final c = args['connector'] as String;
          final notice = await _oneAtATime(() => verb == 'start' ? _startSession(c) : _stopSession(c));
          server.notifyResourceUpdated(_uri);
          return CallToolResult(content: [TextContent(text: jsonEncode({...state(), 'notice': notice}))]);
        },
      );
    }
  }

  Map<String, Object> state() => {
        'rows': [
          for (final c in ['A', 'B'])
            {
              'connector': 'connector $c',
              'state': _state[c]!,
              'meter': 'meter ${_wh[c]} Wh',
              'session': _open[c] == null
                  ? '-'
                  : '${_open[c]!.id} · ${((_wh[c]! - _open[c]!.startWh) / 1000).toStringAsFixed(2)} kWh so far',
            }
        ],
        'bills': [for (final b in _bills) {'line': b}],
        'rule': 'Billed for the energy the charger metered between start and end · ${_money(_centsPerKwh)}/kWh',
        'source': 'C stand-in charger, no hardware',
      };
}
