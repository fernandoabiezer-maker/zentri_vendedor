import '../models/item_cotizacion.dart';
import 'descuentos.dart';

/// Cálculo y payload de cotizaciones con descuentos.
class DescuentoCotizacion {
  static DescuentoResultado calcular({
    required List<ItemCotizacion> items,
    required double ivaPorcentaje,
    String globalTipo = 'ninguno',
    double globalValor = 0,
  }) {
    final entradas = items.map((i) {
      final base = (i.precioBase != null && i.precioBase! > 0)
          ? i.precioBase!
          : i.precioUnitario;
      final tasa = ivaPorcentaje <= 0
          ? 0.0
          : DescuentoCalculadora.tasaDesdePrecios(base, i.precioUnitario);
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
    required List<ItemCotizacion> items,
    required double ivaPorcentaje,
    String globalTipo = 'ninguno',
    double globalValor = 0,
  }) {
    final res = calcular(
      items: items,
      ivaPorcentaje: ivaPorcentaje,
      globalTipo: globalTipo,
      globalValor: globalValor,
    );
    final payload = <Map<String, dynamic>>[];
    for (var i = 0; i < items.length; i++) {
      final it = items[i];
      final l = res.lineas[i];
      final base = (it.precioBase != null && it.precioBase! > 0)
          ? it.precioBase!
          : it.precioUnitario;
      payload.add({
        'id': it.id,
        'nombre': it.nombre,
        'codigo': it.codigo,
        'cantidad': it.cantidad,
        'precio_lista': base,
        'precio_unitario': l.baseNetaUnitaria,
        'precio_final': l.totalUnitario,
        'imagen': it.imagen,
        'descuento_linea_tipo': it.descuentoLineaTipo,
        'descuento_linea_valor': it.descuentoLineaValor,
        'descuento_linea_monto': l.descuentoLinea,
        'descuento_global_tipo': globalTipo,
        'descuento_global_valor': globalValor,
        'descuento_global_monto': l.descuentoGlobal,
        'subtotal': l.baseNeta,
      });
    }
    return payload;
  }

  static double total({
    required List<ItemCotizacion> items,
    required double ivaPorcentaje,
    String globalTipo = 'ninguno',
    double globalValor = 0,
  }) {
    return calcular(
      items: items,
      ivaPorcentaje: ivaPorcentaje,
      globalTipo: globalTipo,
      globalValor: globalValor,
    ).total;
  }
}
