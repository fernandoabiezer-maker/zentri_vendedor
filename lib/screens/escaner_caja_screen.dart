import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:zentri_vendedor/services/escaner_service.dart';

class EscanerCajaScreen extends StatefulWidget {
  const EscanerCajaScreen({super.key});

  @override
  State<EscanerCajaScreen> createState() => _EscanerCajaScreenState();
}

class _EscanerCajaScreenState extends State<EscanerCajaScreen> {
  final EscanerService _service = EscanerService();
  final TextEditingController _codigoController = TextEditingController();
  String? _token;
  bool _vinculando = false;
  String _estado = 'Ingresa el código que muestra la caja web.';
  DateTime _ultimoEnvio = DateTime.fromMillisecondsSinceEpoch(0);
  String _ultimoCodigo = '';

  @override
  void dispose() {
    _codigoController.dispose();
    super.dispose();
  }

  Future<void> _vincular() async {
    final codigo = _codigoController.text.trim();
    if (codigo.length < 4) {
      setState(() => _estado = 'Escribe el código de 6 dígitos que muestra la caja.');
      return;
    }
    setState(() { _vinculando = true; _estado = 'Vinculando...'; });
    final result = await _service.vincular(codigo);
    if (!mounted) return;
    setState(() {
      _vinculando = false;
      if (result['ok'] == true) {
        _token = result['token']?.toString();
        _estado = 'Vinculado. Escanea un código de barras o QR.';
      } else {
        _estado = result['mensaje']?.toString() ?? 'No se pudo vincular.';
      }
    });
  }

  Future<void> _enviarCodigo(String codigo) async {
    final token = _token;
    if (token == null || codigo.isEmpty) return;
    final ahora = DateTime.now();
    if (codigo == _ultimoCodigo && ahora.difference(_ultimoEnvio).inMilliseconds < 1500) {
      return;
    }
    _ultimoCodigo = codigo;
    _ultimoEnvio = ahora;
    final result = await _service.enviarCodigo(token: token, codigo: codigo);
    if (!mounted) return;
    if (result['ok'] == true) {
      SystemSound.play(SystemSoundType.click);
      setState(() => _estado = 'Enviado: $codigo. Puedes escanear el siguiente.');
    } else {
      final status = result['status'];
      setState(() {
        _estado = result['mensaje']?.toString() ?? 'No se pudo enviar el código.';
        if (status == 401 || status == 403) _token = null;
      });
    }
  }

  void _onDetect(BarcodeCapture capture) {
    for (final barcode in capture.barcodes) {
      final value = (barcode.rawValue ?? '').trim();
      if (value.isNotEmpty) {
        _enviarCodigo(value);
        break;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Escanear para caja'),
        backgroundColor: const Color(0xFF1e293b),
        foregroundColor: Colors.white,
        actions: [
          if (_token != null)
            IconButton(
              tooltip: 'Desvincular',
              icon: const Icon(Icons.link_off),
              onPressed: () => setState(() {
                _token = null;
                _estado = 'Ingresa el código que muestra la caja web.';
              }),
            ),
        ],
      ),
      body: _token == null ? _buildVincular() : _buildEscaner(),
    );
  }

  Widget _buildVincular() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.qr_code_scanner, size: 72, color: Color(0xFF2563eb)),
          const SizedBox(height: 12),
          const Text(
            'Vincular teléfono con la caja',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            'En la web abre Ventas → “Usar mi teléfono como escáner”. Allí aparece un código de 6 dígitos. Escríbelo aquí.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _codigoController,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, letterSpacing: 6),
            decoration: const InputDecoration(
              labelText: 'Código de vinculación',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _vinculando ? null : _vincular,
            icon: const Icon(Icons.link),
            label: Text(_vinculando ? 'Vinculando...' : 'Vincular'),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563eb), foregroundColor: Colors.white),
          ),
          const SizedBox(height: 12),
          Text(_estado, textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey)),
        ],
      ),
    );
  }

  Widget _buildEscaner() {
    return Column(
      children: [
        Expanded(
          child: MobileScanner(
            onDetect: _onDetect,
          ),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          color: const Color(0xFF1e293b),
          child: Column(
            children: [
              const Icon(Icons.qr_code_scanner, color: Colors.white),
              const SizedBox(height: 4),
              Text(
                _estado,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
