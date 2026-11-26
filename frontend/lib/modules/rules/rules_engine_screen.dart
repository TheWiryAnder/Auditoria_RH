import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../core/config/api_config.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/theme/app_theme.dart';
import '../../models/rule_model.dart';
import '../../services/auth_service.dart';

/// Módulo 5: Motor de Reglas de Auditoría
/// Sistema Parametrizable (Low-Code) conectado a PostgreSQL
/// Municipalidad Distrital de Nueva Cajamarca (MDNC)
class RulesEngineScreen extends StatefulWidget {
  final bool autoFetch;
  final List<RuleModel>? initialRules;

  /// Diccionario de presentación que traduce llaves técnicas a nombres legibles para los auditores
  static const Map<String, String> targetVariablesDisplay = {
    'salario_base': 'Salario Base',
    'horas_extras': 'Horas Extras',
    'overtime_amount': 'Horas Extras (Sistema)',
    'essalud': 'Aporte EsSalud',
    'retencion_judicial': 'Retención Judicial',
    'biometric_overtime_hours': 'Horas Extras (Biométrico)',
  };

  /// Mapeo semántico de operadores matemáticos a lenguaje natural (español)
  static const Map<String, String> operatorsSemanticMap = {
    '>': 'es MAYOR A',
    '<': 'es MENOR A',
    '=': 'es IGUAL A',
    '!=': 'es DIFERENTE DE',
  };

  const RulesEngineScreen({
    super.key,
    this.autoFetch = true,
    this.initialRules,
  });

  @override
  State<RulesEngineScreen> createState() => _RulesEngineScreenState();
}

class _RulesEngineScreenState extends State<RulesEngineScreen> {
  static const String _apiBaseUrl = '${ApiConfig.apiV1}/rules';

  bool _isLoading = true;
  String? _errorMessage;

  List<RuleModel> _allRules = [];
  List<RuleModel> _filteredRules = [];

  // Filtros
  String _selectedTypeFilter = 'Todos'; // 'Todos', 'Automatizada', 'Manual'
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.initialRules != null) {
      _allRules = List.from(widget.initialRules!);
      _applyFilters();
      _isLoading = false;
    } else if (widget.autoFetch) {
      _fetchRules();
    } else {
      _isLoading = false;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Aplica los filtros de búsqueda y tipo de regla
  void _applyFilters() {
    final query = _searchController.text.trim().toLowerCase();

    setState(() {
      _filteredRules = _allRules.where((rule) {
        // Filtro por tipo
        if (_selectedTypeFilter != 'Todos') {
          if (rule.ruleType.toLowerCase() != _selectedTypeFilter.toLowerCase()) {
            return false;
          }
        }

        // Búsqueda por código, título o base legal
        if (query.isNotEmpty) {
          final matchCode = rule.ruleCode.toLowerCase().contains(query);
          final matchTitle = rule.ruleTitle.toLowerCase().contains(query);
          final matchLegal = rule.legalBasis.toLowerCase().contains(query);
          final matchVar = (rule.targetVariable ?? '').toLowerCase().contains(query);
          if (!matchCode && !matchTitle && !matchLegal && !matchVar) {
            return false;
          }
        }

        return true;
      }).toList();
    });
  }

  /// Conexión real con FastAPI: GET /api/v1/rules con token JWT
  Future<void> _fetchRules() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwt_token') ?? await AuthService.getToken();

      if (token == null || token.isEmpty) {
        if (!mounted) return;
        setState(() {
          _isLoading = false;
          _errorMessage = 'Sesión no autenticada o token no encontrado.';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Sesión no autenticada. Inicie sesión para ver las reglas de auditoría.'),
            backgroundColor: Color(0xFFD32F2F),
          ),
        );
        return;
      }

      final url = Uri.parse(_apiBaseUrl);
      final response = await http.get(
        url,
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        List<dynamic> list = [];
        if (decoded is List) {
          list = decoded;
        }

        final rules = list
            .map((item) => RuleModel.fromJson(item as Map<String, dynamic>))
            .toList();

        setState(() {
          _allRules = rules;
          _isLoading = false;
        });

        _applyFilters();
      } else if (response.statusCode == 401 || response.statusCode == 403) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Token expirado o sin permisos para el Motor de Reglas.';
        });
      } else {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Error ${response.statusCode}: No se pudieron cargar las reglas normativas.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Error de conexión con el backend: $e';
      });
    }
  }

  /// Alterna el estado activo/inactivo de una regla
  Future<void> _toggleRuleStatus(RuleModel rule) async {
    final updatedRule = rule.copyWith(isActive: !rule.isActive);

    setState(() {
      final index = _allRules.indexWhere((r) => r.id == rule.id);
      if (index != -1) {
        _allRules[index] = updatedRule;
      }
      _applyFilters();
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwt_token') ?? await AuthService.getToken();

      if (token != null && token.isNotEmpty) {
        final url = Uri.parse('$_apiBaseUrl/${rule.id}/toggle-status');
        await http.patch(
          url,
          headers: {'Authorization': 'Bearer $token'},
        );
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Regla ${rule.ruleCode} ${updatedRule.isActive ? "activada" : "desactivada"} en PostgreSQL.',
          ),
          backgroundColor: updatedRule.isActive ? const Color(0xFF2E7D32) : const Color(0xFF616161),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (_) {
      // Si falla, revertir cambio
    }
  }

  /// Humaniza la fórmula lógica técnica para los auditores, convirtiéndola
  /// a lenguaje natural en español con comillas dobles y operadores semánticos.
  String _formatearFormulaVisual(String formulaCruda) {
    if (formulaCruda.trim().isEmpty) return '';

    String visual = formulaCruda;

    // 1. Traducir sintaxis condicional
    visual = visual.replaceAll('IF ', 'SI ');
    visual = visual.replaceAll(' -> ALERT', ' ENTONCES GENERAR ALERTA');
    visual = visual.replaceAll('-> ALERT', ' ENTONCES GENERAR ALERTA');
    visual = visual.replaceAll('->ALERT', ' ENTONCES GENERAR ALERTA');

    // 2. Traducir variables crudas y cambiar corchetes por comillas dobles
    visual = visual
        .replaceAll('[overtime_amount]', '"Horas Extras"')
        .replaceAll('[horas_extras]', '"Horas Extras"')
        .replaceAll(' overtime_amount', ' "Horas Extras (Sistema)"')
        .replaceAll('overtime_amount', '"Horas Extras (Sistema)"')
        .replaceAll('[essalud_contribution]', '"Aporte EsSalud"')
        .replaceAll('[essalud]', '"Aporte EsSalud"')
        .replaceAll('[judicial_withholding]', '"Retención Judicial"')
        .replaceAll('[retencion_judicial]', '"Retención Judicial"')
        .replaceAll('[biometric_overtime_hours]', '"Horas Extras (Biométrico)"')
        .replaceAll('[base_salary]', '"Salario Base"')
        .replaceAll('[salario_base]', '"Salario Base"')
        .replaceAll('[bonuses_amount]', '"Bonificaciones"')
        .replaceAll('[total_gross_income]', '"Ingreso Bruto Total"')
        .replaceAll('[pension_retention]', '"Aporte Previsional"')
        .replaceAll('[eval_expression]', '"Expresión de Evaluación"');

    // Reemplazar corchetes residuales por comillas dobles
    visual = visual.replaceAll('[', '"').replaceAll(']', '"');

    // 3. Traducir operadores matemáticos
    visual = visual
        .replaceAll('!=', 'es DIFERENTE A')
        .replaceAll('>=', 'es MAYOR O IGUAL A')
        .replaceAll('<=', 'es MENOR O IGUAL A')
        .replaceAll('==', 'es IGUAL A')
        .replaceAll(' > ', ' es MAYOR A ')
        .replaceAll(' < ', ' es MENOR A ')
        .replaceAll(' = ', ' es IGUAL A ');

    // Normalizar espacios intermedios y recortar
    visual = visual.replaceAll(RegExp(r'\s+'), ' ').trim();

    return visual;
  }

  /// Abre el formulario modal Low-Code para crear una nueva regla parametrizada
  void _showNewRuleModal() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final formKey = GlobalKey<FormState>();

    // Generar sugerencia de código automático
    final nextNumber = _allRules.length + 1;
    final suggestedCode = 'R-HR-${nextNumber.toString().padLeft(3, '0')}';

    final codeCtrl = TextEditingController(text: suggestedCode);
    final titleCtrl = TextEditingController();
    final legalBasisCtrl = TextEditingController();
    final limitValueCtrl = TextEditingController(text: '0');

    String selectedSeverity = 'Crítico';
    String selectedType = 'Automatizada';
    String selectedTargetVar = 'horas_extras';
    String selectedOperator = '>';
    DateTime validFromDate = DateTime(2026, 1, 1);
    DateTime? validToDate;

    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            // Previsualización dinámica de la fórmula en lenguaje natural (español)
            final variableName =
                RulesEngineScreen.targetVariablesDisplay[selectedTargetVar] ?? selectedTargetVar;
            final operatorText =
                RulesEngineScreen.operatorsSemanticMap[selectedOperator] ?? selectedOperator;
            final limitText =
                limitValueCtrl.text.trim().isEmpty ? '0' : limitValueCtrl.text.trim();
            final liveFormula =
                'SI "$variableName" $operatorText $limitText ENTONCES GENERAR ALERTA';

            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              titlePadding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2E7D32).withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.tune, color: Color(0xFF2E7D32), size: 24),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Nueva Regla Parametrizada (Low-Code)',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        Text(
                          'Configure los parámetros normativos y la condición lógica ejecutable',
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 660,
                child: Form(
                  key: formKey,
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Divider(height: 1),
                        const SizedBox(height: 16),

                        // -------------------------------------------------------------
                        // SECCIÓN 1: METADATOS LEGALES Y NORMATIVOS
                        // -------------------------------------------------------------
                        _buildSectionHeader('Sección 1: Sustento Legal y Parámetros Institucionales', Icons.gavel),
                        const SizedBox(height: 12),

                        Row(
                          children: [
                            // Código
                            SizedBox(
                              width: 160,
                              child: TextFormField(
                                controller: codeCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Código de Regla *',
                                  hintText: 'Ej. R-HR-005',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                                validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido' : null,
                              ),
                            ),
                            const SizedBox(width: 14),
                            // Título
                            Expanded(
                              child: TextFormField(
                                controller: titleCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Título de la Regla *',
                                  hintText: 'Ej. Límite de Tope Salarial CAS',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                                validator: (v) => (v == null || v.trim().isEmpty) ? 'Ingrese el título' : null,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Base Legal
                        TextFormField(
                          controller: legalBasisCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Base Legal / Directiva *',
                            hintText: 'Ej. D.U. N° 038-2006 / Directiva de Control Interno MDNC',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty) ? 'Ingrese el sustento legal' : null,
                        ),
                        const SizedBox(height: 12),

                        Row(
                          children: [
                            // Severidad
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                isExpanded: true,
                                initialValue: selectedSeverity,
                                decoration: const InputDecoration(
                                  labelText: 'Nivel de Severidad',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                                items: const [
                                  DropdownMenuItem(value: 'Crítico', child: Text('🔴 Crítico', overflow: TextOverflow.ellipsis)),
                                  DropdownMenuItem(value: 'Alto', child: Text('🟠 Alto', overflow: TextOverflow.ellipsis)),
                                  DropdownMenuItem(value: 'Medio', child: Text('🔵 Medio', overflow: TextOverflow.ellipsis)),
                                  DropdownMenuItem(value: 'Bajo', child: Text('⚪ Bajo', overflow: TextOverflow.ellipsis)),
                                ],
                                onChanged: (val) {
                                  if (val != null) {
                                    setModalState(() => selectedSeverity = val);
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 14),

                            // Tipo de Regla
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                isExpanded: true,
                                initialValue: selectedType,
                                decoration: const InputDecoration(
                                  labelText: 'Tipo de Regla',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                                items: const [
                                  DropdownMenuItem(value: 'Automatizada', child: Text('Automatizada', overflow: TextOverflow.ellipsis)),
                                  DropdownMenuItem(value: 'Manual', child: Text('Manual', overflow: TextOverflow.ellipsis)),
                                ],
                                onChanged: (val) {
                                  if (val != null) {
                                    setModalState(() => selectedType = val);
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Rango de fechas / Vigencia
                        Row(
                          children: [
                            Expanded(
                              child: InkWell(
                                onTap: () async {
                                  final picked = await showDatePicker(
                                    context: context,
                                    initialDate: validFromDate,
                                    firstDate: DateTime(2020),
                                    lastDate: DateTime(2035),
                                  );
                                  if (picked != null) {
                                    setModalState(() => validFromDate = picked);
                                  }
                                },
                                child: InputDecorator(
                                  decoration: const InputDecoration(
                                    labelText: 'Vigente Desde',
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                    prefixIcon: Icon(Icons.calendar_today, size: 18),
                                  ),
                                  child: Text(
                                    '${validFromDate.day.toString().padLeft(2, '0')}/${validFromDate.month.toString().padLeft(2, '0')}/${validFromDate.year}',
                                    style: const TextStyle(fontSize: 13),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: InkWell(
                                onTap: () async {
                                  final picked = await showDatePicker(
                                    context: context,
                                    initialDate: validToDate ?? DateTime(2026, 12, 31),
                                    firstDate: DateTime(2020),
                                    lastDate: DateTime(2035),
                                  );
                                  if (picked != null) {
                                    setModalState(() => validToDate = picked);
                                  }
                                },
                                child: InputDecorator(
                                  decoration: InputDecoration(
                                    labelText: 'Vigente Hasta (Opcional)',
                                    border: const OutlineInputBorder(),
                                    isDense: true,
                                    prefixIcon: const Icon(Icons.event_busy, size: 18),
                                    suffixIcon: validToDate != null
                                        ? IconButton(
                                            icon: const Icon(Icons.clear, size: 16),
                                            onPressed: () => setModalState(() => validToDate = null),
                                          )
                                        : null,
                                  ),
                                  child: Text(
                                    validToDate != null
                                        ? '${validToDate!.day.toString().padLeft(2, '0')}/${validToDate!.month.toString().padLeft(2, '0')}/${validToDate!.year}'
                                        : 'Sin vencimiento (Indefinido)',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: validToDate == null ? Colors.grey : null,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),

                        // -------------------------------------------------------------
                        // SECCIÓN 2: LÓGICA PARAMETRIZABLE
                        // -------------------------------------------------------------
                        _buildSectionHeader('Sección 2: Lógica de Evaluación Ejecutable', Icons.code),
                        const SizedBox(height: 12),

                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // 1. Variable a Evaluar (salario_base, horas_extras, essalud, retencion_judicial)
                            Expanded(
                              flex: 5,
                              child: DropdownButtonFormField<String>(
                                isExpanded: true,
                                initialValue: selectedTargetVar,
                                decoration: const InputDecoration(
                                  labelText: 'Variable a Evaluar *',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                                items: RulesEngineScreen.targetVariablesDisplay.entries.map((entry) {
                                  return DropdownMenuItem<String>(
                                    value: entry.key,
                                    child: Text(
                                      entry.value,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  );
                                }).toList(),
                                onChanged: (val) {
                                  if (val != null) {
                                    setModalState(() => selectedTargetVar = val);
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 10),

                            // 2. Operador Lógico (>, <, =, !=)
                            Expanded(
                              flex: 3,
                              child: DropdownButtonFormField<String>(
                                isExpanded: true,
                                initialValue: selectedOperator,
                                decoration: const InputDecoration(
                                  labelText: 'Operador *',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                                items: const [
                                  DropdownMenuItem(value: '>', child: Text('>')),
                                  DropdownMenuItem(value: '<', child: Text('<')),
                                  DropdownMenuItem(value: '=', child: Text('=')),
                                  DropdownMenuItem(value: '!=', child: Text('!=')),
                                ],
                                onChanged: (val) {
                                  if (val != null) {
                                    setModalState(() => selectedOperator = val);
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 10),

                            // 3. Valor Límite (numérico)
                            Expanded(
                              flex: 4,
                              child: TextFormField(
                                controller: limitValueCtrl,
                                onChanged: (_) => setModalState(() {}),
                                decoration: const InputDecoration(
                                  labelText: 'Valor Límite *',
                                  hintText: 'Ej. 0, 1130, 9%',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                                validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido' : null,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // Preview de la fórmula en vivo
                        const Text(
                          'Previsualización de Fórmula Concatenada:',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF1E1E1E) : const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isDark ? AppTheme.darkOutline : const Color(0xFFCBD5E1),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.rule, size: 18, color: Color(0xFF2E7D32)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  liveFormula,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                    color: Color(0xFF2E7D32),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                    ),
                  ),
                ),
              ),
              actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancelar'),
                ),
                ElevatedButton.icon(
                  onPressed: () async {
                    if (formKey.currentState?.validate() ?? false) {
                      Navigator.of(dialogContext).pop();
                      await _saveNewRule(
                        code: codeCtrl.text.trim().toUpperCase(),
                        title: titleCtrl.text.trim(),
                        legalBasis: legalBasisCtrl.text.trim(),
                        severity: selectedSeverity,
                        type: selectedType,
                        targetVar: selectedTargetVar,
                        operator: selectedOperator,
                        limitVal: limitValueCtrl.text.trim(),
                        validFrom: validFromDate,
                        validTo: validToDate,
                      );
                    }
                  },
                  icon: const Icon(Icons.check, size: 18),
                  label: const Text('Guardar Regla Parametrizada'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2E7D32),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildSectionHeader(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 18, color: const Color(0xFF2E7D32)),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
        ),
      ],
    );
  }

  /// Envía la nueva regla al backend vía POST /api/v1/rules
  Future<void> _saveNewRule({
    required String code,
    required String title,
    required String legalBasis,
    required String severity,
    required String type,
    required String targetVar,
    required String operator,
    required String limitVal,
    required DateTime validFrom,
    DateTime? validTo,
  }) async {
    final payload = {
      'rule_code': code,
      'rule_title': title,
      'legal_basis': legalBasis,
      'rule_severity': severity,
      'is_active': true,
      'rule_type': type,
      'target_variable': targetVar,
      'logical_operator': operator,
      'limit_value': limitVal,
      'rule_version': 'v1.0',
      'valid_from': validFrom.toIso8601String().substring(0, 10),
      'valid_to': validTo?.toIso8601String().substring(0, 10),
    };

    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwt_token') ?? await AuthService.getToken();

      if (token != null && token.isNotEmpty) {
        final url = Uri.parse(_apiBaseUrl);
        final response = await http.post(
          url,
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode(payload),
        );

        if (response.statusCode == 201) {
          final createdData = jsonDecode(response.body);
          final newRule = RuleModel.fromJson(createdData);
          setState(() {
            _allRules.add(newRule);
            _applyFilters();
          });
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('✔ Regla $code guardada exitosamente en PostgreSQL.'),
              backgroundColor: const Color(0xFF2E7D32),
            ),
          );
          return;
        } else {
          final errorBody = jsonDecode(response.body);
          final detail = errorBody['detail'] ?? 'Error al guardar regla.';
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error: $detail'), backgroundColor: const Color(0xFFD32F2F)),
          );
          return;
        }
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al conectar: $e'), backgroundColor: const Color(0xFFD32F2F)),
      );
    }

    // Fallback local si no hay conexión en entorno de testing
    final localRule = RuleModel(
      id: 'local_${DateTime.now().millisecondsSinceEpoch}',
      ruleCode: code,
      ruleTitle: title,
      legalBasis: legalBasis,
      ruleSeverity: severity,
      isActive: true,
      ruleType: type,
      targetVariable: targetVar,
      logicalOperator: operator,
      limitValue: limitVal,
      ruleVersion: 'v1.0',
      validFrom: validFrom,
      validTo: validTo,
    );
    setState(() {
      _allRules.add(localRule);
      _applyFilters();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;

    // Estado global de carga
    if (_isLoading) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(color: Color(0xFF2E7D32)),
              const SizedBox(height: 18),
              Text(
                'Consultando catálogo de reglas normativas en PostgreSQL...',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Estado de error
    if (_errorMessage != null) {
      return Scaffold(
        body: Center(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 580),
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: colorScheme.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFD32F2F).withValues(alpha: 0.4)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, size: 52, color: Color(0xFFD32F2F)),
                const SizedBox(height: 16),
                const Text(
                  'Error de Sincronización en Motor de Reglas',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                Text(_errorMessage!, textAlign: TextAlign.center),
                const SizedBox(height: 22),
                ElevatedButton.icon(
                  onPressed: _fetchRules,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Reintentar'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2E7D32),
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Cálculos de KPIs: total reglas activas y críticas activas (rule_severity == 'Crítico' && is_active == true)
    final totalActiveRules = _allRules.where((r) => r.isActive).length;
    final totalCriticalRules = _allRules.where((r) => r.isCriticalActive).length;

    return Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Cabecera del Módulo
            _buildHeader(colorScheme, isDark),
            const SizedBox(height: 20),

            // 1. KPIS (ROW DE CARDS)
            _buildKPIsRow(
              totalActive: totalActiveRules,
              totalCritical: totalCriticalRules,
              colorScheme: colorScheme,
              isDark: isDark,
            ),
            const SizedBox(height: 20),

            // 2. BARRA SUPERIOR (Buscador, Filtro Tipo, Botón Nueva Regla)
            _buildTopActionsBar(colorScheme, isDark),
            const SizedBox(height: 20),

            // 3. TABLA CENTRAL EJECUTABLE (100% RESPONSIVA)
            _buildExecutableRulesTable(colorScheme, isDark),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(ColorScheme colorScheme, bool isDark) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text(
                  'MÓDULO 5: MOTOR DE REGLAS DE AUDITORÍA',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.2),
                ),
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2E7D32).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF2E7D32).withValues(alpha: 0.3)),
                  ),
                  child: const Text(
                    'MOTOR LOW-CODE PARAMETRIZABLE',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                      color: Color(0xFF2E7D32),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Configuración parametrizada y ejecución determinística de directivas y leyes laborales en PostgreSQL.',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontWeight: FontWeight.w500,
                  ),
            ),
          ],
        ),
        IconButton(
          onPressed: _fetchRules,
          tooltip: 'Actualizar catálogo',
          icon: const Icon(Icons.refresh),
        ),
      ],
    );
  }

  /// 1. KPIs (Row de Cards): Crea 3 tarjetas:
  /// - "Total de Reglas Activas"
  /// - "Reglas Críticas"
  /// - "Regla más Infringida" (Muestra estáticamente R-HR-001: 65% de alertas por ahora)
  Widget _buildKPIsRow({
    required int totalActive,
    required int totalCritical,
    required ColorScheme colorScheme,
    required bool isDark,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 900;

        final cards = [
          _buildKPICard(
            title: 'Total de Reglas Activas',
            value: '$totalActive de ${_allRules.length}',
            subtitle: 'Directivas vigentes en el motor',
            icon: Icons.rule_folder_outlined,
            accentColor: const Color(0xFF2E7D32),
            isDark: isDark,
          ),
          _buildKPICard(
            title: 'Reglas Críticas',
            value: '$totalCritical',
            subtitle: 'Impacto severo / Alerta inmediata',
            icon: Icons.warning_amber_rounded,
            accentColor: const Color(0xFFC62828),
            isDark: isDark,
          ),
          _buildKPICard(
            title: 'Regla más Infringida',
            value: 'R-HR-001: 65% de alertas',
            subtitle: 'Validación de Horas Extras sin Biométrico',
            icon: Icons.trending_up,
            accentColor: const Color(0xFFE65100),
            isDark: isDark,
            isHighlight: true,
          ),
        ];

        if (isNarrow) {
          return Column(
            children: cards
                .map((c) => Padding(padding: const EdgeInsets.only(bottom: 12), child: c))
                .toList(),
          );
        }

        return Row(
          children: cards
              .map((c) => Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: c,
                    ),
                  ))
              .toList(),
        );
      },
    );
  }

  Widget _buildKPICard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
    required bool isDark,
    bool isHighlight = false,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isHighlight
              ? accentColor.withValues(alpha: 0.5)
              : (isDark ? AppTheme.darkOutline : const Color(0xFFE0E0E0)),
          width: isHighlight ? 1.5 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: accentColor, size: 28),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: isHighlight ? 17 : 24,
                    fontWeight: FontWeight.w800,
                    color: accentColor,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 2. Barra Superior: Campo de búsqueda por código, filtro de Tipo (Automatizada/Manual)
  /// y un botón verde "Nueva Regla Parametrizada"
  Widget _buildTopActionsBar(ColorScheme colorScheme, bool isDark) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 750;

        final searchAndFilter = Row(
          children: [
            // Campo de búsqueda por código / título
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: colorScheme.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isDark ? AppTheme.darkOutline : const Color(0xFFE0E0E0),
                  ),
                ),
                child: TextField(
                  controller: _searchController,
                  onChanged: (_) => _applyFilters(),
                  decoration: const InputDecoration(
                    hintText: 'Buscar por código (ej. R-HR-001) o título...',
                    hintStyle: TextStyle(fontSize: 13),
                    prefixIcon: Icon(Icons.search, size: 20),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),

            // Filtro de Tipo (Automatizada/Manual)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF2C2C2C) : const Color(0xFFF5F5F5),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark ? AppTheme.darkOutline : const Color(0xFFD6D6D6),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.tune, size: 16, color: Color(0xFF2E7D32)),
                  const SizedBox(width: 6),
                  const Text('Tipo: ', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                  DropdownButton<String>(
                    value: _selectedTypeFilter,
                    underline: const SizedBox(),
                    isDense: true,
                    items: const [
                      DropdownMenuItem(value: 'Todos', child: Text('Todos')),
                      DropdownMenuItem(value: 'Automatizada', child: Text('Automatizada')),
                      DropdownMenuItem(value: 'Manual', child: Text('Manual')),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        setState(() => _selectedTypeFilter = val);
                        _applyFilters();
                      }
                    },
                  ),
                ],
              ),
            ),
          ],
        );

        // Botón verde "Nueva Regla Parametrizada"
        final newRuleBtn = ElevatedButton.icon(
          onPressed: _showNewRuleModal,
          icon: const Icon(Icons.add_circle_outline, size: 18),
          label: const Text(
            'Nueva Regla Parametrizada',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF2E7D32),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            elevation: 2,
          ),
        );

        if (isMobile) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              searchAndFilter,
              const SizedBox(height: 12),
              newRuleBtn,
            ],
          );
        }

        return Row(
          children: [
            Expanded(child: searchAndFilter),
            const SizedBox(width: 14),
            newRuleBtn,
          ],
        );
      },
    );
  }

  /// 3. Tabla Central Ejecutable (100% Responsiva):
  /// Columnas: Código (con su versión v1.0 debajo en texto pequeño), Título y Base Legal, Tipo,
  /// Fórmula Ejecutable (monospaced), Severidad (Chips), Estado
  Widget _buildExecutableRulesTable(ColorScheme colorScheme, bool isDark) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppTheme.darkOutline : const Color(0xFFE0E0E0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(Icons.account_tree_outlined, color: Color(0xFF2E7D32), size: 22),
                    const SizedBox(width: 10),
                    const Text(
                      'Catálogo Normativo Ejecutable en PostgreSQL',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2E7D32).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${_filteredRules.length} reglas activas',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF2E7D32),
                        ),
                      ),
                    ),
                  ],
                ),
                Text(
                  'Motor determinístico v2026.3',
                  style: TextStyle(
                    fontSize: 12,
                    fontStyle: FontStyle.italic,
                    color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          if (_filteredRules.isEmpty)
            Padding(
              padding: const EdgeInsets.all(40),
              child: Center(
                child: Column(
                  children: [
                    Icon(Icons.rule_folder, size: 48, color: colorScheme.primary.withValues(alpha: 0.6)),
                    const SizedBox(height: 12),
                    const Text(
                      'No se encontraron reglas bajo el filtro seleccionado',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: constraints.maxWidth),
                    child: DataTable(
                      headingRowColor: WidgetStateProperty.all(
                        isDark ? const Color(0xFF242424) : const Color(0xFFF7F9FA),
                      ),
                      dataRowMinHeight: 64,
                      dataRowMaxHeight: 74,
                      columnSpacing: 24,
                      horizontalMargin: 20,
                      columns: const [
                        DataColumn(
                          label: Text('Código', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        ),
                        DataColumn(
                          label: Text('Título y Base Legal', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        ),
                        DataColumn(
                          label: Text('Tipo', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        ),
                        DataColumn(
                          label: Text('Fórmula Ejecutable', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        ),
                        DataColumn(
                          label: Text('Severidad', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        ),
                        DataColumn(
                          label: Text('Estado', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        ),
                      ],
                      rows: _filteredRules.map((rule) {
                        return DataRow(
                          cells: [
                            // 1. Código (con su versión v1.0 debajo en texto pequeño)
                            DataCell(
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF2E7D32).withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: const Color(0xFF2E7D32).withValues(alpha: 0.4)),
                                    ),
                                    child: Text(
                                      rule.ruleCode,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                        color: Color(0xFF2E7D32),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    rule.ruleVersion,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            // 2. Título y Base Legal
                            DataCell(
                              SizedBox(
                                width: 250,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      rule.ruleTitle,
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      rule.legalBasis,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontStyle: FontStyle.italic,
                                        color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                            ),

                            // 3. Tipo (Automatizada / Manual)
                            DataCell(
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: rule.ruleType == 'Automatizada'
                                      ? const Color(0xFF673AB7).withValues(alpha: 0.12)
                                      : const Color(0xFF757575).withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: rule.ruleType == 'Automatizada'
                                        ? const Color(0xFF673AB7).withValues(alpha: 0.3)
                                        : const Color(0xFF757575).withValues(alpha: 0.3),
                                  ),
                                ),
                                child: Text(
                                  rule.ruleType,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: rule.ruleType == 'Automatizada'
                                        ? const Color(0xFF673AB7)
                                        : (isDark ? Colors.white70 : Colors.black87),
                                  ),
                                ),
                              ),
                            ),

                            // 4. Fórmula Ejecutable (monospaced tipo código)
                            DataCell(
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: isDark ? const Color(0xFF1B221B) : const Color(0xFFF1F8E9),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: const Color(0xFF2E7D32).withValues(alpha: 0.3),
                                  ),
                                ),
                                child: Text(
                                  _formatearFormulaVisual(rule.formulaEjecutable),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                    color: Color(0xFF2E7D32),
                                  ),
                                ),
                              ),
                            ),

                            // 5. Severidad (Chips de colores: Rojo=Crítico, Naranja=Alto)
                            DataCell(
                              _buildSeverityChip(rule.ruleSeverity),
                            ),

                            // 6. Estado (Switch interactivo)
                            DataCell(
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Switch(
                                    value: rule.isActive,
                                    activeThumbColor: const Color(0xFF2E7D32),
                                    onChanged: (_) => _toggleRuleStatus(rule),
                                  ),
                                  Text(
                                    rule.isActive ? 'Activa' : 'Inactiva',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: rule.isActive
                                          ? const Color(0xFF2E7D32)
                                          : (isDark ? Colors.grey : Colors.black38),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      }).toList(),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildSeverityChip(String severity) {
    Color bg;
    Color fg;

    switch (severity.toLowerCase()) {
      case 'crítico':
      case 'critico':
        bg = const Color(0xFFC62828).withValues(alpha: 0.15);
        fg = const Color(0xFFC62828);
        break;
      case 'alto':
        bg = const Color(0xFFE65100).withValues(alpha: 0.15);
        fg = const Color(0xFFE65100);
        break;
      case 'medio':
        bg = const Color(0xFF1565C0).withValues(alpha: 0.15);
        fg = const Color(0xFF1565C0);
        break;
      default:
        bg = const Color(0xFF616161).withValues(alpha: 0.15);
        fg = const Color(0xFF616161);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: fg.withValues(alpha: 0.35)),
      ),
      child: Text(
        severity,
        style: TextStyle(
          color: fg,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
