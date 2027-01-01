import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:zentri_vendedor/services/escaner_service.dart';
import 'package:zentri_vendedor/providers/carrito_provider.dart';
import 'package:zentri_vendedor/screens/carrito_screen.dart';
import 'package:provider/provider.dart';

class EscanerCajaScreen extends StatefulWidget {
  final String? initialMode;
  const EscanerCajaScreen({super.key, this.initialMode});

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
  bool _escaneandoCaja = false;
  bool _cargandoSesion = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialMode == 'app') {
      _modo = 'app';
      _estado = 'Facturando en esta app. Escanea un producto.';
      _limpiarCajaGuardada();
    }
  }

  Future<void> _limpiarCajaGuardada() async {
    final stored = await _service.leerSesion();
    final token = stored['token'];
    if (token != null && token.isNotEmpty) {
      await _service.cerrarSesion(token);
      await _service.borrarSesion();
    }
  }

  @override
  void dispose() {
    _codigoController.dispose();
    _camController.dispose();
    super.dispose();
  }

  Future<void> _vincular() async {
    await _vincularConCodigo(_codigoController.text.trim());
  }

  Future<void> _vincularConCodigo(String codigo) async {
    if (codigo.length < 4) {
      setState(() =>
          _estado = 'Escribe el código de 6 dígitos que muestra la caja.');
      return;
    }
    setState(() {
      _vinculando = true;
      _estado = 'Vinculando...';
    });
    final result = await _service.vincular(codigo);
    if (!mounted || _modo != 'caja') return;
    final ok = result['ok'] == true;
    final token = result['token']?.toString();
    if (ok && token != null) {
      await _service.guardarSesion(token: token, codigo: codigo);
    }
    if (!mounted) return;
    setState(() {
      _vinculando = false;
      if (ok) {
        _token = token;
        _codigoCaja = codigo;
        _escaneandoCaja = false;
        _estado =
            'Caja web ${_codigoCaja ?? ''} vinculada. El vínculo quedó guardado.';
      } else {
        _estado = result['mensaje']?.toString() ?? 'No se pudo vincular.';
      }
    });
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

  Future<void> _elegirModo(String modo) async {
    if (_vinculando) return;
    if (modo == 'app') {
      await _limpiarCajaGuardada();
      if (!mounted) return;
      setState(() {
        _modo = 'app';
        _token = null;
        _codigoCaja = null;
        _escaneandoCaja = false;
        _cargandoSesion = false;
        _vinculando = false;
        _estado = 'Facturando en esta app. Escanea un producto.';
      });
      return;
    }

    setState(() {
      _modo = 'caja';
      _token = null;
      _codigoCaja = null;
      _escaneandoCaja = false;
      _cargandoSesion = true;
      _vinculando = false;
      _estado = 'Buscando vínculo guardado...';
    });
    final stored = await _service.leerSesion();
    final token = stored['token'];
    if (token != null && token.isNotEmpty) {
      final res = await _service.estadoSesion(token);
      if (!mounted) return;
      if (res['ok'] == true) {
        setState(() {
          _token = token;
          _codigoCaja = res['codigo']?.toString() ?? stored['codigo'] ?? '';
          _cargandoSesion = false;
          _escaneandoCaja = false;
          _estado =
              'Caja web ${_codigoCaja ?? ''} vinculada. La cámara se abre solo al facturar.';
        });
        return;
      }
      final status = res['status'];
      if (status == 401 || status == 403) {
        await _service.borrarSesion();
        if (!mounted) return;
        setState(() {
          _modo = null;
          _token = null;
          _codigoCaja = null;
          _cargandoSesion = false;
          _estado =
              'La caja dejó de escuchar. Elige otra caja o factura en esta app.';
        });
        return;
      }
      setState(() {
        _token = token;
        _codigoCaja = stored['codigo'] ?? '';
        _cargandoSesion = false;
        _estado =
            'No se pudo validar la caja ahora. Abre la cámara para reintentar.';
      });
      return;
    }
    if (!mounted) return;
    setState(() {
      _cargandoSesion = false;
      _token = null;
      _codigoCaja = null;
      _estado = 'Facturando en caja web. Vincula la caja que vas a usar.';
    });
  }

  void _cambiarModo() {
    setState(() {
      _modo = null;
      _token = null;
      _codigoCaja = null;
      _vinculando = false;
      _escaneandoCaja = false;
      _cargandoSesion = false;
      _estado = 'Elige dónde facturar.';
    });
  }

  Future<void> _abrirCamaraCaja() async {
    final token = _token;
    if (token == null || _cargandoSesion) return;
    setState(() {
      _cargandoSesion = true;
      _estado = 'Verificando caja...';
    });
    final res = await _service.estadoSesion(token);
    if (!mounted) return;
    if (res['ok'] == true) {
      setState(() {
        _cargandoSesion = false;
        _escaneandoCaja = true;
        _estado =
            'Caja web ${_codigoCaja ?? ''} vinculada. Escanea un producto.';
      });
      return;
    }
    final status = res['status'];
    if (status == 401 || status == 403) {
      await _service.borrarSesion();
      if (!mounted) return;
      setState(() {
        _modo = null;
        _token = null;
        _codigoCaja = null;
        _cargandoSesion = false;
        _escaneandoCaja = false;
        _estado =
            'La caja dejó de escuchar. Elige otra caja o factura en esta app.';
      });
    } else {
      setState(() {
        _cargandoSesion = false;
        _estado = 'No se pudo validar la caja. Revisa la conexión y reintenta.';
      });
    }
  }

  Future<void> _desconectarCaja({bool confirmar = false}) async {
    if (confirmar) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Desconectar de la caja'),
          content: const Text(
              'La caja web dejará de escuchar. El teléfono quedará libre para vincular otra caja o facturar en la app.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Desconectar'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    final token = _token;
    if (token != null && token.isNotEmpty) {
      await _service.cerrarSesion(token);
    }
    await _service.borrarSesion();
    if (!mounted) return;
    setState(() {
      _modo = null;
      _token = null;
      _codigoCaja = null;
      _vinculando = false;
      _escaneandoCaja = false;
      _cargandoSesion = false;
      _estado = 'Caja desconectada. Elige otra caja o factura en esta app.';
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

  Future<void> _abrirCarrito() async {
    if (_modo != 'app') return;
    try {
      await _camController.stop();
    } catch (_) {}
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CarritoScreen(fromScanner: true)),
    );
    if (!mounted || _modo != 'app') return;
    try {
      await _camController.start();
    } catch (_) {}
  }

  Future<void> _enviarCodigoLocal(String codigo) async {
    if (_modo != 'app') return;
    final ahora = DateTime.now();
    if (codigo == _ultimoCodigo &&
        ahora.difference(_ultimoEnvio).inMilliseconds < 1500) {
      return;
    }
    _ultimoCodigo = codigo;
    _ultimoEnvio = ahora;
    final result = await _service.buscarProducto(codigo);
    if (!mounted || _modo != 'app') return;
    if (result['ok'] != true || result['producto'] == null) {
      setState(() =>
          _estado = result['mensaje']?.toString() ?? 'Producto no encontrado.');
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
            imagen:
                p['imagen_url'] is String ? p['imagen_url'] as String : null,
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
    if (codigo == _ultimoCodigo &&
        ahora.difference(_ultimoEnvio).inMilliseconds < 1500) {
      return;
    }
    _ultimoCodigo = codigo;
    _ultimoEnvio = ahora;
    final result = await _service.enviarCodigo(token: token, codigo: codigo);
    if (!mounted) return;
    if (result['ok'] == true) {
      SystemSound.play(SystemSoundType.click);
      setState(
          () => _estado = 'Enviado: $codigo. Puedes escanear el siguiente.');
    } else {
      final status = result['status'];
      if (status == 401 || status == 403) {
        await _service.borrarSesion();
        if (!mounted) return;
        setState(() {
          _modo = null;
          _token = null;
          _codigoCaja = null;
          _escaneandoCaja = false;
          _estado =
              'La caja dejó de escuchar. Elige otra caja o factura en esta app.';
        });
      } else {
        setState(() {
          _estado =
              result['mensaje']?.toString() ?? 'No se pudo enviar el código.';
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
          if (_modo == 'app')
            Consumer<CarritoProvider>(
              builder: (context, carrito, _) {
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    IconButton(
                      tooltip: 'Ver carrito y finalizar venta',
                      icon: const Icon(Icons.shopping_cart),
                      onPressed: _abrirCarrito,
                    ),
                    if (carrito.totalItems > 0)
                      Positioned(
                        right: 4,
                        top: 4,
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: const BoxDecoration(
                            color: Colors.orange,
                            shape: BoxShape.circle,
                          ),
                          constraints:
                              const BoxConstraints(minWidth: 18, minHeight: 18),
                          child: Text(
                            carrito.totalItemsLabel,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          if (_modo == 'app' || (_modo == 'caja' && _escaneandoCaja))
            IconButton(
              tooltip: 'Linterna',
              icon: const Icon(Icons.flashlight_on),
              onPressed: () => _camController.toggleTorch(),
            ),
          if (_modo == 'caja' && _token != null)
            IconButton(
              tooltip: 'Desconectar de esta caja',
              icon: const Icon(Icons.link_off),
              onPressed: () => _desconectarCaja(confirmar: true),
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
    if (_cargandoSesion) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 10),
            Text('Verificando vínculo de caja...'),
          ],
        ),
      );
    }
    if (_token == null) return _buildVincular();
    if (_escaneandoCaja) return _buildEscanerCaja();
    return _buildCajaVinculada();
  }

  Widget _buildCajaVinculada() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.point_of_sale, size: 72, color: Color(0xFF0f766e)),
          const SizedBox(height: 12),
          Text(
            'Caja web ${_codigoCaja ?? ''} vinculada',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            'El vínculo queda guardado en el teléfono. No se abre la cámara ni se consumen datos hasta que toques “Abrir cámara para facturar”.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey),
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: _cargandoSesion ? null : _abrirCamaraCaja,
            icon: const Icon(Icons.camera_alt),
            label: const Text('Abrir cámara para facturar'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0f766e),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => _desconectarCaja(),
            icon: const Icon(Icons.link_off),
            label: const Text('Desconectar de esta caja'),
          ),
          const SizedBox(height: 12),
          Text(_estado,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.grey)),
        ],
      ),
    );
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
            style: const TextStyle(
                color: Colors.orange, fontWeight: FontWeight.bold),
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
                        Text('Facturar en esta app',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 16)),
                        SizedBox(height: 4),
                        Text(
                            'Agrega productos al carrito de esta app, revisa el carrito y continúa escaneando. No se envía a ninguna caja web; si había una caja vinculada, se desconecta.',
                            style: TextStyle(fontSize: 12, color: Colors.grey)),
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
                        Text('Facturar en caja web (PC)',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 16)),
                        SizedBox(height: 4),
                        Text(
                            'Se vincula una vez y queda guardada. La cámara se abre solo cuando vas a facturar. Solo esa caja recibe el producto.',
                            style: TextStyle(fontSize: 12, color: Colors.grey)),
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
    return Column(
      children: [
        Expanded(
          child: _buildEscanerBase(
            etiqueta: 'Facturando en esta app',
            estado: _estado,
          ),
        ),
        _buildCarritoResumen(),
      ],
    );
  }

  Widget _buildCarritoResumen() {
    return Consumer<CarritoProvider>(
      builder: (context, carrito, _) {
        if (carrito.items.isEmpty) return const SizedBox.shrink();
        return Material(
          color: const Color(0xFF0f766e),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  const Icon(Icons.shopping_cart,
                      color: Colors.white, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${carrito.totalItemsLabel} producto(s) · \$${carrito.totalUsd.toStringAsFixed(2)}',
                      style: const TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: _abrirCarrito,
                    icon: const Icon(Icons.point_of_sale, size: 18),
                    label: const Text('Ver carrito'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF0f766e),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      minimumSize: const Size(0, 36),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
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
                style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14),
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
                  style: TextStyle(
                      color: Colors.white,
                      decoration: TextDecoration.underline),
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
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.bold),
            ),
            if (detalle != null && detalle.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(detalle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 12)),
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
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6)
            ],
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontSize: 28, fontWeight: FontWeight.bold, letterSpacing: 6),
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
            style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2563eb),
                foregroundColor: Colors.white),
          ),
          const SizedBox(height: 12),
          Text(_estado,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.grey)),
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
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(6)
                          ],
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
