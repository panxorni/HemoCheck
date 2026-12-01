/// Clase utilitaria que agrupa las validaciones de entrada para el registro
/// de solicitudes hospitalarias y confirmación de despachos (RF-24, CU-22).
class DespachoValidators {
  /// Valida que la cantidad de unidades requeridas ingresada corresponda a un
  /// número entero positivo mayor a `0`.
  ///
  /// Retorna un mensaje descriptivo si [value] es nulo, vacío, no entero o
  /// menor o igual a `0`. Retorna `null` si el valor es válido.
  static String? validateCantidadRequerida(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'La cantidad requerida es obligatoria';
    }

    final cantidad = int.tryParse(value.trim());
    if (cantidad == null) {
      return 'Debe ser un número entero';
    }

    if (cantidad <= 0) {
      return 'La cantidad debe ser mayor a 0';
    }

    return null;
  }
}