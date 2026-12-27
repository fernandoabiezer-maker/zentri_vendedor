// ============================================================
// Cálculo de descuentos de línea y globales.
// El precio de entrada es la base antes de IVA. El descuento de
// línea se aplica primero, luego el global se reparte en forma
// proporcional y finalmente se calcula el IVA sobre el neto.
// ============================================================
import 'dart:math' as math;

class DescuentoEntrada {
  final double cantidad;
  final double base;
  final double tasa;
  final String tipoLinea;
  final double valorLinea;

  const DescuentoEntrada({
    required this.cantidad,
    required this.base,
    required this.tasa,
    this.tipoLinea = 'ninguno',
    this.valorLinea = 0,
  });
}

class DescuentoLineaResultado {
  final double cantidad;
  final double baseLista;
  final double descuentoLinea;
  final double baseLinea;
  final double descuentoGlobal;
  final double baseNeta;
  final double tasa;
  final double iva;
  final double totalLinea;

  const DescuentoLineaResultado({
    required this.cantidad,
    required this.baseLista,
    required this.descuentoLinea,
    required this.baseLinea,
    required this.descuentoGlobal,
    required this.baseNeta,
    required this.tasa,
    required this.iva,
    required this.totalLinea,
  });

  double get baseNetaUnitaria => cantidad > 0 ? baseNeta / cantidad : 0;
  double get totalUnitario => cantidad > 0 ? totalLinea / cantidad : 0;
}

class DescuentoResultado {
  final List<DescuentoLineaResultado> lineas;
  final double subtotalLista;
  final double descuentoLinea;
  final double descuentoGlobal;
  final double baseImponible;
  final double montoExento;
  final double montoIva;
  final double total;

  const DescuentoResultado({
    required this.lineas,
    required this.subtotalLista,
    required this.descuentoLinea,
    required this.descuentoGlobal,
    required this.baseImponible,
    required this.montoExento,
    required this.montoIva,
    required this.total,
  });
}

class DescuentoCalculadora {
  static double _r2(double v) {
    if (!v.isFinite) return 0;
    return (v * 100).round() / 100;
  }

  static String _tipo(String t) {
    final s = (t).toLowerCase();
    return (s == 'porcentaje' || s == 'monto') ? s : 'ninguno';
  }

  static double _monto(double base, String tipo, double valor) {
    if (valor <= 0 || base <= 0) return 0;
    if (tipo == 'porcentaje') {
      return _r2(base * math.min(100.0, valor) / 100);
    }
    if (tipo == 'monto') {
      return _r2(math.min(base, valor));
    }
    return 0;
  }

  /// Tasa implícita entre precio base y precio final.
  static double tasaDesdePrecios(double base, double finalUnitario) {
    if (base <= 0 || finalUnitario <= 0) return 0;
    final f = finalUnitario / base;
    if (f <= 1.000001) return 0;
    return f - 1;
  }

  static DescuentoResultado calcular(
    List<DescuentoEntrada> items, {
    String globalTipo = 'ninguno',
    double globalValor = 0,
  }) {
    final normalizados = <Map<String, dynamic>>[];
    for (final it in items) {
      final cant = math.max(0.0, it.cantidad);
      final base = math.max(0.0, it.base);
      final baseLista = _r2(cant * base);
      final tipo = _tipo(it.tipoLinea);
      final valor = math.max(0.0, it.valorLinea);
      final descLinea = _monto(baseLista, tipo, valor);
      final baseLinea = _r2(math.max(0.0, baseLista - descLinea));
      normalizados.add({
        'cantidad': cant,
        'base': base,
        'baseLista': baseLista,
        'tipoLinea': tipo,
        'valorLinea': valor,
        'descuentoLinea': descLinea,
        'baseLinea': baseLinea,
        'tasa': math.max(0.0, it.tasa),
      });
    }

    final baseGlobal = _r2(
      normalizados.fold<double>(0, (s, it) => s + (it['baseLinea'] as double)),
    );
    final gt = _tipo(globalTipo);
    final gv = math.max(0.0, globalValor);
    final descGlobal = _monto(baseGlobal, gt, gv);
    var restante = descGlobal;
    var ultimo = -1;
    for (var i = 0; i < normalizados.length; i++) {
      if ((normalizados[i]['baseLinea'] as double) > 0) ultimo = i;
    }

    final lineas = <DescuentoLineaResultado>[];
    var subtotalLista = 0.0;
    var descLineaTotal = 0.0;
    var descGlobalTotal = 0.0;
    var baseImponible = 0.0;
    var montoExento = 0.0;
    var montoIva = 0.0;
    var total = 0.0;

    for (var i = 0; i < normalizados.length; i++) {
      final it = normalizados[i];
      final baseLinea = it['baseLinea'] as double;
      var alloc = 0.0;
      if (descGlobal > 0 && baseGlobal > 0 && baseLinea > 0) {
        if (i == ultimo) {
          alloc = _r2(restante);
        } else {
          alloc = _r2(descGlobal * baseLinea / baseGlobal);
        }
        if (alloc > baseLinea) alloc = baseLinea;
        restante = _r2(restante - alloc);
      }
      final baseNeta = _r2(math.max(0.0, baseLinea - alloc));
      final tasa = it['tasa'] as double;
      final iva = _r2(baseNeta * tasa);
      final totalLinea = _r2(baseNeta + iva);

      lineas.add(DescuentoLineaResultado(
        cantidad: it['cantidad'] as double,
        baseLista: it['baseLista'] as double,
        descuentoLinea: it['descuentoLinea'] as double,
        baseLinea: baseLinea,
        descuentoGlobal: alloc,
        baseNeta: baseNeta,
        tasa: tasa,
        iva: iva,
        totalLinea: totalLinea,
      ));

      subtotalLista += it['baseLista'] as double;
      descLineaTotal += it['descuentoLinea'] as double;
      descGlobalTotal += alloc;
      if (tasa > 0) {
        baseImponible += baseNeta;
      } else {
        montoExento += baseNeta;
      }
      montoIva += iva;
      total += totalLinea;
    }

    return DescuentoResultado(
      lineas: lineas,
      subtotalLista: _r2(subtotalLista),
      descuentoLinea: _r2(descLineaTotal),
      descuentoGlobal: _r2(descGlobalTotal),
      baseImponible: _r2(baseImponible),
      montoExento: _r2(montoExento),
      montoIva: _r2(montoIva),
      total: _r2(total),
    );
  }
}
