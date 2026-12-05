const standardPhaseTitles = [
  'Solicitud recibida',
  'Cotización y aprobación',
  'Planificación',
  'Producción audiovisual',
  'Edición y postproducción',
  'Revisión',
  'Entrega final',
  'Proyecto finalizado',
];

const standardPhaseBasisPoints = [0, 1429, 2857, 4286, 5714, 7143, 8571, 10000];

String phaseIdAt(int index) => 'phase_${index + 1}';

int standardPhaseIndex(String id) =>
    List.generate(standardPhaseTitles.length, phaseIdAt).indexOf(id);

List<String> standardPhaseStatuses(int selectedIndex) {
  if (selectedIndex < 0 || selectedIndex >= standardPhaseTitles.length) {
    throw ArgumentError('Selecciona una fase válida.');
  }
  return List.generate(standardPhaseTitles.length, (index) {
    if (index < selectedIndex ||
        selectedIndex == standardPhaseTitles.length - 1) {
      return 'completed';
    }
    return index == selectedIndex ? 'in_progress' : 'pending';
  });
}

String formatProgress(int basisPoints) {
  if (basisPoints < 0 || basisPoints > 10000) {
    throw ArgumentError('Porcentaje de progreso inválido.');
  }
  final value = basisPoints / 100;
  return '${value.toStringAsFixed(basisPoints % 100 == 0 ? 0 : 2).replaceAll('.', ',')}%';
}
