import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';

const remoteCacheTool = 'clear_remote_playback_cache';
const _versions = ['2025-11-25', '2025-06-18', '2025-03-26'];

Future<Response> handleCacheMcp(
  Request request,
  Future<int> Function() clear,
) async {
  Object? id;
  Response reply(Map<String, Object?> payload, [int status = 200]) => Response(
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
    body: jsonEncode({'jsonrpc': '2.0', 'id': id, ...payload}),
  );
  Response error(int code, String message, [int status = 200]) => reply({
    'error': {'code': code, 'message': message},
  }, status);

  final version = request.headers['mcp-protocol-version'];
  if (version != null && !_versions.contains(version)) {
    return error(-32600, 'Unsupported protocol version', 400);
  }
  final Object? message;
  try {
    message = jsonDecode(await request.readAsString());
  } on FormatException {
    return error(-32700, 'Parse error', 400);
  }
  if (message is! Map<String, dynamic> ||
      message['jsonrpc'] != '2.0' ||
      message['method'] is! String) {
    return error(-32600, 'Invalid request', 400);
  }
  if (!message.containsKey('id')) return Response(202);
  if (message['id'] is! String && message['id'] is! int) {
    return error(-32600, 'Invalid request ID', 400);
  }
  id = message['id'];
  final params = message['params'] ?? const <String, dynamic>{};
  if (params is! Map<String, dynamic>) return error(-32602, 'Invalid params');
  switch (message['method']) {
    case 'initialize':
      final requested = params['protocolVersion'];
      return reply({
        'result': {
          'protocolVersion':
              _versions.contains(requested) ? requested : _versions.first,
          'capabilities': {'tools': {}},
          'serverInfo': {'name': 'smplayer-cache', 'version': '1.0.0'},
        },
      });
    case 'ping':
      return reply({'result': {}});
    case 'tools/list':
      return reply({
        'result': {
          'tools': [
            {
              'name': remoteCacheTool,
              'description':
                  'Clear only SMPlayer remote playback audio cache. Keeps downloads, local music and cache limit. Files in use are released after playback reads finish.',
              'inputSchema': {
                'type': 'object',
                'properties': {},
                'additionalProperties': false,
              },
              'annotations': {
                'destructiveHint': true,
                'idempotentHint': true,
                'openWorldHint': false,
              },
            },
          ],
        },
      });
    case 'tools/call':
      final args = params['arguments'] ?? const <String, dynamic>{};
      if (params['name'] != remoteCacheTool ||
          args is! Map ||
          args.isNotEmpty) {
        return error(-32602, 'Expected $remoteCacheTool with no arguments');
      }
      try {
        final bytes = await clear();
        return reply({
          'result': {
            'content': [
              {
                'type': 'text',
                'text':
                    'Cleared $bytes bytes of remote playback cache. Files in use are deleted when released.',
              },
            ],
            'structuredContent': {'clearedBytes': bytes},
          },
        });
      } on FileSystemException {
        return reply({
          'result': {
            'isError': true,
            'content': [
              {
                'type': 'text',
                'text': 'Could not clear remote playback cache.',
              },
            ],
          },
        });
      }
    default:
      return error(-32601, 'Method not found');
  }
}
