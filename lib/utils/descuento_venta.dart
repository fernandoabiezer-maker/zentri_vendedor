import '../models/item_carrito.dart';
import 'descuentos.dart';

class DescuentoVenta {
  static DescuentoResultado calcular({
    required List<ItemCarrito> items,
    String globalTipo = 'ninguno',
    double globalValor = 0,
  }) {
    final entradas = items.map((i) {
      final base = (i.precioBase != null && i.precioBase! > 0)
          ? i.precioBase!
          : i.precio;
      final tasa = DescuentoCalculadora.tasaDesdePrecios(base, i.precio);
      return DescuentoEntrada(
        cantidad: i.cantidad,
        base: base,
        tasa: tasa,
        tipoLinea: i.descuentoLineaTipo,
        valorLinea: i.descuentoLineaValor,
      );
    }).toList();
    return DescuentoCalculadora.calcular(
      entradas,
      globalTipo: globalTipo,
      globalValor: globalValor,
    );
  }

  static List<Map<String, dynamic>> itemsPayload({
    required List<ItemCarrito> items,
    String globalTipo = 'ninguno',
    double globalValor = 0,
  }) {
    final res = calcular(
      items: items,
      globalTipo: globalTipo,
      globalValor: globalValor,
    );
    final payload = <Map<String, dynamic>>[];
    for (var i = 0; i < items.length; i++) {
      final it = items[i];
      final l = res.lineas[i];
      final base = (it.precioBase != null && it.precioBase! > 0)
          ? it.precioBase!
          : it.precio;
      payload.add({
        'id': it.productoId,
        'nombre': it.nombre,
        'cantidad': it.cantidad,
        'precio_venta': l.baseNetaUnitaria,
        'precio_lista': base,
        'precio_final': l.totalUnitario,
        'tasa': l.tasa,
        'descuento_linea_tipo': it.descuentoLineaTipo,
        'descuento_linea_valor': it.descuentoLineaValor,
        'descuento_linea_monto': l.descuentoLinea,
        'descuento_global_tipo': globalTipo,
        'descuento_global_valor': globalValor,
        'descuento_global_monto': l.descuentoGlobal,
        'costo_actual': 0,
      });
    }
    return payload;
  }
}
