import 'dart:convert';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'http_client_stub.dart'
    if (dart.library.js_interop) 'http_client_web.dart';

void main() {
  runApp(const ReServeExampleApp());
}

class ReServeExampleApp extends StatelessWidget {
  const ReServeExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ReServe Flutter Example',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static const _apiBaseUrl = 'http://localhost:5433/api';

  final http.Client _client = createHttpClient();
  final TextEditingController _usernameController = TextEditingController(
    text: 'demo',
  );

  bool _loading = false;
  String _status =
      'Not logged in. Try "Fetch Items" to see 401, or "Login" first.';
  List<Map<String, dynamic>> _items = const [];

  @override
  void dispose() {
    _client.close();
    _usernameController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    setState(() => _loading = true);
    try {
      final response = await _client.post(
        Uri.parse('$_apiBaseUrl/login'),
        headers: {'content-type': 'application/json'},
        body: jsonEncode({'username': _usernameController.text}),
      );
      setState(() {
        _status = 'POST /login -> ${response.statusCode}: ${response.body}';
      });
    } catch (e) {
      setState(() => _status = 'Login error: $e');
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _fetchItems() async {
    setState(() => _loading = true);
    try {
      final response = await _client.get(Uri.parse('$_apiBaseUrl/items'));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final rawItems = (data['items'] as List<dynamic>? ?? const []);
        setState(() {
          _items = rawItems.cast<Map<String, dynamic>>();
          _status = 'GET /items -> 200 OK (${_items.length} items)';
        });
      } else {
        setState(() {
          _items = const [];
          _status = 'GET /items -> ${response.statusCode}: ${response.body}';
        });
      }
    } catch (e) {
      setState(() => _status = 'Fetch error: $e');
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _logout() async {
    setState(() => _loading = true);
    try {
      final response = await _client.post(Uri.parse('$_apiBaseUrl/logout'));
      setState(() {
        _items = const [];
        _status = 'POST /logout -> ${response.statusCode}: ${response.body}';
      });
    } catch (e) {
      setState(() => _status = 'Logout error: $e');
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ReServe Flutter Example')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Flutter runs on localhost and calls ReServe (http://localhost:5433/api), '
                'which proxies to http://localhost.direct:8081 with CORS + Cookie rewriting.',
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _usernameController,
                decoration: const InputDecoration(
                  labelText: 'Username',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  FilledButton(
                    onPressed: _loading ? null : _login,
                    child: const Text('Login'),
                  ),
                  FilledButton.tonal(
                    onPressed: _loading ? null : _fetchItems,
                    child: const Text('Fetch Items'),
                  ),
                  OutlinedButton(
                    onPressed: _loading ? null : _logout,
                    child: const Text('Logout'),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text(_status, style: Theme.of(context).textTheme.bodyMedium),
              const SizedBox(height: 16),
              Expanded(
                child: ListView.builder(
                  itemCount: _items.length,
                  itemBuilder: (context, index) {
                    final item = _items[index];
                    return ListTile(
                      leading: CircleAvatar(child: Text('${item['id']}')),
                      title: Text('${item['name']}'),
                      subtitle: Text('Status: ${item['status']}'),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
