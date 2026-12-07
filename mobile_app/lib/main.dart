import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

void main() {
  runApp(const SipreApp());
}

class SipreApp extends StatelessWidget {
  const SipreApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SIPRE - Microseguros',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0A2540)),
        useMaterial3: true,
      ),
      home: const PolicyLookupScreen(),
    );
  }
}

class PolicyLookupScreen extends StatefulWidget {
  const PolicyLookupScreen({super.key});

  @override
  State<PolicyLookupScreen> createState() => _PolicyLookupScreenState();
}

class _PolicyLookupScreenState extends State<PolicyLookupScreen> {
  final TextEditingController _idController =
      TextEditingController(text: 'V-12345678');

  // Ajusta esta URL al IP o dominio donde corra tu servidor Delphi + Horse
  static const String _baseUrl = 'http://localhost:9000';

  bool _isLoading = false;
  String? _errorMessage;
  List<dynamic> _policies = [];

  Future<void> _fetchPolicies() async {
    final nationalId = _idController.text.trim().toUpperCase();
    if (nationalId.isEmpty) {
      setState(() => _errorMessage = 'Ingresa una cédula o documento válido.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _policies = [];
    });

    try {
      final uri = Uri.parse('$_baseUrl/v1/policies/$nationalId');
      final response = await http.get(uri).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        setState(() {
          _policies = (data['active_policies'] as List<dynamic>? ?? []);
        });
      } else {
        setState(() {
          _errorMessage = 'Error del servidor (${response.statusCode}).';
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'No se pudo conectar con SIPRE API: $e';
      });
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _idController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('SIPRE • Protección por Remesas'),
        backgroundColor: const Color(0xFF0A2540),
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Consulta tu microseguro activo',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            const Text(
              'Cobertura activada automáticamente al recibir remesas.',
              style: TextStyle(color: Colors.black54),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _idController,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'Cédula del beneficiario',
                      hintText: 'Ej. V-12345678',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton.icon(
                  onPressed: _isLoading ? null : _fetchPolicies,
                  icon: const Icon(Icons.search),
                  label: const Text('Consultar'),
                ),
              ],
            ),
            const SizedBox(height: 20),
            if (_isLoading)
              const Center(child: CircularProgressIndicator())
            else if (_errorMessage != null)
              Card(
                color: Colors.red.shade50,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    _errorMessage!,
                    style: TextStyle(color: Colors.red.shade900),
                  ),
                ),
              )
            else if (_policies.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'No hay micropólizas activas para mostrar. Realiza una consulta o envía una remesa de prueba.',
                  ),
                ),
              )
            else
              Expanded(
                child: ListView.builder(
                  itemCount: _policies.length,
                  itemBuilder: (context, index) {
                    final policy = _policies[index] as Map<String, dynamic>;
                    final coverage =
                        policy['coverage'] as Map<String, dynamic>? ?? {};

                    return Card(
                      elevation: 2,
                      margin: const EdgeInsets.only(bottom: 12),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  policy['policy_number']?.toString() ?? '',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                                Chip(
                                  label: Text(
                                    policy['status']?.toString() ?? 'ACTIVE',
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              policy['plan_name']?.toString() ?? '',
                              style: const TextStyle(fontSize: 15),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Vigente hasta: ${policy['end_date'] ?? ''}',
                              style: const TextStyle(color: Colors.black54),
                            ),
                            if (coverage.isNotEmpty) ...[
                              const Divider(height: 20),
                              const Text(
                                'Coberturas incluidas:',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 4),
                              ...coverage.entries.map(
                                (e) => Text('• ${e.key}: ${e.value}'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
