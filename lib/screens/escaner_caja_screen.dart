import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:zentri_vendedor/services/escaner_service.dart';
import 'package:zentri_vendedor/providers/carrito_provider.dart';
import 'package:provider/provider.dart';

class EscanerCajaScreen extends StatefulWidget {
  const EscanerCajaScreen({super.key});

  @override
  State<EscanerCajaScreen> createState() => _EscanerCajaScreenState();
}

class _EscanerCajaScreenState extends State<EscanerCajaScreen> {
  final EscanerService _service = EscanerService();
  final TextEditingController _codigoController = TextEditingController();
  late final MobileScannerController _camController = MobileScannerController(
    cameraResolution: const Size(1280, 720),
  );
  String? _modo; // 'app' = carrito local | 'caja' = caja web
  String? _token;
  String? _codigoCaja;
  bool _vinculando = false;
  String _estado = 'Elige dónde facturar.';
  DateTime _ultimoEnvio = DateTime.fromMillisecondsSinceEpoch(0);
  String _ultimoCodigo = '';
  Timer? _sesionTimer;
  bool _consultandoSesion = false;

  @override
  void dispose() {
    _sesionTimer?.cancel();
    _codigoController.dispose();
    _camController.dispose();
    super.dispose();
  }

  void _detenerSeguimientoSesion() {
    _sesionTimer?.cancel();
    _sesionTimer = null;
  }

  void _iniciarSeguimientoSesion() {
    _detenerSeguimientoSesion();
    if (_modo != 'caja' || _token == null) return;
    _sesionTimer = Timer.periodic(const Duration(seconds: 3), (_) => _verificarSesion());
  }

  Future<void> _verificarSesion() async {
    if (_modo != 'caja' || _token == null || _consultandoSesion) return;
    final token = _token!;
    _consultandoSesion = true;
    final result = await _service.estadoSesion(token);
    _consultandoSesion = false;
    if (!mounted || _modo != 'caja' || _token != token) return;
    if (result['ok'] == true) return;
    final status = result['status'];
    if (status == 401 || status == 403) {
      _detenerSeguimientoSesion();
      setState(() {
        _modo = null;
        _token = null;
        _codigoCaja = null;
        _vinculando = false;
        _estado = 'La caja dejó de escuchar. Elige otra caja o factura en esta app.';
      });
    }
  }

  Future<void> _vincular() async {
    await _vincularConCodigo(_codigoController.text.trim());
  }

  Future<void> _vincularConCodigo(String codigo) async {
    if (codigo.length < 4) {
      setState(() => _estado = 'Escribe el código de 6 dígitos que muestra la caja.');
      return;
    }
    setState(() { _vinculando = true; _estado = 'Vinculando...'; });
    final result = await _service.vincular(codigo);
    if (!mounted || _modo != 'caja') return;
    final ok = result['ok'] == true;
    setState(() {
      _vinculando = false;
      if (ok) {
        _token = result['token']?.toString();
        _codigoCaja = codigo;
        _estado = 'Caja web ${_codigoCaja ?? ''} vinculada. Escanea un producto.';
      } else {
        _estado = result['mensaje']?.toString() ?? 'No se pudo vincular.';
      }
    });
    if (ok) _iniciarSeguimientoSesion();
  }

  Future<void> _escanearQrVinculacion() async {
    final codigo = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const _QrVinculacionScreen()),
    );
    if (codigo == null || codigo.isEmpty) return;
    _codigoController.text = codigo;
    await _vincularConCodigo(codigo);
  }

  void _elegirModo(String modo) {
    _detenerSeguimientoSesion();
    setState(() {
      _modo = modo;
      _token = null;
      _codigoCaja = null;
      _vinculando = false;
      _estado = modo == 'app'
          ? 'Facturando en esta app. Escanea un producto.'
          : 'Facturando en caja web. Vincula la caja que vas a usar.';
    });
  }

  void _cambiarModo() {
    _detenerSeguimientoSesion();
    setState(() {
      _modo = null;
      _token = null;
      _codigoCaja = null;
      _vinculando = false;
      _estado = 'Elige dónde facturar.';
    });
  }

  Future<void> _pedirCodigoManual() async {
    final ctrl = TextEditingController();
    final codigo = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Escribir código manual'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.text,
          decoration: const InputDecoration(
            labelText: 'Código o identificador',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (v) => Navigator.pop(dialogContext, v.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, ctrl.text.trim()),
            child: const Text('Enviar'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (!mounted || codigo == null || codigo.isEmpty) return;
    if (_modo == 'app') {
      await _enviarCodigoLocal(codigo);
    } else if (_modo == 'caja' && _token != null) {
      await _enviarCodigo(codigo);
    }
  }

  Future<void> _enviarCodigoLocal(String codigo) async {
    if (_modo != 'app') return;
    final ahora = DateTime.now();
    if (codigo == _ultimoCodigo && ahora.difference(_ultimoEnvio).inMilliseconds < 1500) {
      return;
    }
    _ultimoCodigo = codigo;
    _ultimoEnvio = ahora;
    final result = await _service.buscarProducto(codigo);
    if (!mounted || _modo != 'app') return;
    if (result['ok'] != true || result['producto'] == null) {
      setState(() => _estado = result['mensaje']?.toString() ?? 'Producto no encontrado.');
      return;
    }
    final p = Map<String, dynamic>.from(result['producto'] as Map);
    final stock = (p['stock'] as num?)?.toDouble() ?? 0;
    if (stock <= 0) {
      setState(() => _estado = 'Sin stock: ${p['nombre'] ?? codigo}');
      return;
    }
    try {
      context.read<CarritoProvider>().agregarProducto(
            productoId: (p['id'] as num).toInt(),
            nombre: (p['nombre'] ?? '').toString(),
            codigo: (p['codigo'] ?? '').toString(),
            precio: (p['precio_final'] as num?)?.toDouble() ?? 0,
            precioBase: (p['precio_venta'] as num?)?.toDouble() ?? 0,
            imagen: p['imagen_url'] is String ? p['imagen_url'] as String : null,
            cantidad: 1,
          );
      SystemSound.play(SystemSoundType.click);
      setState(() => _estado = 'Agregado a esta app: ${p['nombre'] ?? codigo}');
    } catch (e) {
      setState(() => _estado = 'No se pudo agregar al carrito: $e');
    }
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
      if (status == 401 || status == 403) {
        _detenerSeguimientoSesion();
        setState(() {
          _modo = null;
          _token = null;
          _codigoCaja = null;
          _estado = 'La caja dejó de escuchar. Elige otra caja o factura en esta app.';
        });
      } else {
        setState(() {
          _estado = result['mensaje']?.toString() ?? 'No se pudo enviar el código.';
        });
      }
    }
  }

  void _onDetect(BarcodeCapture capture) {
    for (final barcode in capture.barcodes) {
      final value = (barcode.rawValue ?? '').trim();
      if (value.isEmpty) continue;
      if (_modo == 'app') {
        _enviarCodigoLocal(value);
      } else if (_modo == 'caja' && _token != null) {
        _enviarCodigo(value);
      }
      break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Escanear con teléfono'),
        backgroundColor: const Color(0xFF1e293b),
        foregroundColor: Colors.white,
        actions: [
          if (_modo == 'app' || (_modo == 'caja' && _token != null))
            IconButton(
              tooltip: 'Linterna',
              icon: const Icon(Icons.flashlight_on),
              onPressed: () => _camController.toggleTorch(),
            ),
          if (_modo != null)
            IconButton(
              tooltip: 'Cambiar modo',
              icon: const Icon(Icons.swap_horiz),
              onPressed: _cambiarModo,
            ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_modo == null) return _buildSeleccionModo();
    if (_modo == 'app') return _buildEscanerLocal();
    if (_token == null) return _buildVincular();
    return _buildEscanerCaja();
  }

  Widget _buildSeleccionModo() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Icon(Icons.qr_code_scanner, size: 64, color: Color(0xFF0f766e)),
        const SizedBox(height: 8),
        const Text(
          '¿Dónde vas a facturar?',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text(
          'Elige un solo destino. El producto escaneado se envía únicamente al modo seleccionado.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.grey),
        ),
        if (_estado.isNotEmpty && _estado != 'Elige dónde facturar.') ...[
          const SizedBox(height: 10),
          Text(
            _estado,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.orange, fontWeight: FontWeight.bold),
          ),
        ],
        const SizedBox(height: 20),
        Card(
          child: InkWell(
            onTap: () => _elegirModo('app'),
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(Icons.phone_android, color: Color(0xFF2563eb), size: 36),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Facturar en esta app', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        SizedBox(height: 4),
                        Text('Agrega el producto al carrito de esta app. No se envía a ninguna caja web.', style: TextStyle(fontSize: 12, color: Colors.grey)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: InkWell(
            onTap: () => _elegirModo('caja'),
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(Icons.point_of_sale, color: Color(0xFF0f766e), size: 36),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Facturar en caja web (PC)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        SizedBox(height: 4),
                        Text('Vincula una caja específica escaneando su QR. Solo esa caja recibe el producto. No se agrega al carrito de la app.', style: TextStyle(fontSize: 12, color: Colors.grey)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEscanerLocal() {
    return _buildEscanerBase(
      etiqueta: 'Facturando en esta app',
      estado: _estado,
    );
  }

  Widget _buildEscanerCaja() {
    return _buildEscanerBase(
      etiqueta: 'Caja web ${_codigoCaja ?? ''} vinculada',
      estado: _estado,
    );
  }

  Widget _buildEscanerBase({required String etiqueta, required String estado}) {
    return Column(
      children: [
        Expanded(
          child: MobileScanner(
            controller: _camController,
            onDetect: _onDetect,
            errorBuilder: (context, error, child) => _buildCameraError(error),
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
                etiqueta,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
              ),
              const SizedBox(height: 4),
              Text(
                estado,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
              const SizedBox(height: 4),
              TextButton.icon(
                onPressed: _pedirCodigoManual,
                icon: const Icon(Icons.keyboard, color: Colors.white, size: 18),
                label: const Text(
                  'Escribir código manual',
                  style: TextStyle(color: Colors.white, decoration: TextDecoration.underline),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCameraError(MobileScannerException error) {
    final detalle = error.errorDetails?.message;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.no_photography, size: 56, color: Colors.white70),
            const SizedBox(height: 10),
            Text(
              'No se pudo activar la cámara (${error.errorCode.name}).',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
            if (detalle != null && detalle.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(detalle, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ],
            const SizedBox(height: 10),
            ElevatedButton(
              onPressed: () => _camController.start(),
              child: const Text('Reintentar cámara'),
            ),
          ],
        ),
      ),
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
            'Vincular esta app con una caja web',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            'En la caja web que vas a usar abre Ventas → “Usar mi teléfono como escáner”. Escanea su QR o escribe su código. Solo esa caja recibirá los productos. No se agregan al carrito de esta app.',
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
          OutlinedButton.icon(
            onPressed: _vinculando ? null : _escanearQrVinculacion,
            icon: const Icon(Icons.qr_code_scanner),
            label: const Text('Escanear QR de la caja'),
          ),
          const SizedBox(height: 8),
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

}


class _QrVinculacionScreen extends StatefulWidget {
  const _QrVinculacionScreen();

  @override
  State<_QrVinculacionScreen> createState() => _QrVinculacionScreenState();
}

class _QrVinculacionScreenState extends State<_QrVinculacionScreen> {
  bool _encontrado = false;
  final TextEditingController _manualCtrl = TextEditingController();
  late final MobileScannerController _qrController = MobileScannerController(
    cameraResolution: const Size(1280, 720),
    formats: const [BarcodeFormat.qrCode],
  );

  @override
  void dispose() {
    _manualCtrl.dispose();
    _qrController.dispose();
    super.dispose();
  }

  void _usarCodigoManual() {
    final code = _manualCtrl.text.trim();
    if (code.isEmpty) return;
    _encontrado = true;
    Navigator.pop(context, code);
  }

  void _onDetect(BarcodeCapture capture) {
    if (_encontrado) return;
    for (final barcode in capture.barcodes) {
      final value = (barcode.rawValue ?? '').trim();
      if (value.startsWith('ZENTRI-ESCANER:')) {
        _encontrado = true;
        final code = value.substring('ZENTRI-ESCANER:'.length).trim();
        Navigator.pop(context, code);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Escanear QR de la caja'),
        backgroundColor: const Color(0xFF1e293b),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Linterna',
            icon: const Icon(Icons.flashlight_on),
            onPressed: () => _qrController.toggleTorch(),
          ),
        ],
      ),
      body: Stack(
        children: [
          MobileScanner(
            controller: _qrController,
            onDetect: _onDetect,
            errorBuilder: (context, error, child) => Center(
              child: Text(
                'No se pudo activar la cámara (${error.errorCode.name}).',
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              color: Colors.black.withOpacity(0.75),
              padding: const EdgeInsets.all(14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Apunta al QR que muestra la caja web. Si no lo detecta, escribe el código aquí.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _manualCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                          style: const TextStyle(fontSize: 18),
                          maxLength: 6,
                          decoration: const InputDecoration(
                            hintText: 'Código de 6 dígitos',
                            filled: true,
                            fillColor: Colors.white,
                            border: OutlineInputBorder(),
                            isDense: true,
                            counterText: '',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: _usarCodigoManual,
                        child: const Text('Vincular'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
