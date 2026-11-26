import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import '../../core/config/api_config.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/theme/app_theme.dart';
import '../../models/evidence_file_model.dart';
import '../../services/auth_service.dart';
import '../../services/evidence_session_service.dart';
import '../../services/audit_session_provider.dart';

/// Pantalla del Módulo 3: Recolección de Evidencias y Cadena de Custodia
/// Municipalidad Distrital de Nueva Cajamarca (MDNC)
/// Diseñado bajo directrices forenses ISO/IEC 27037 e ISO/IEC 27001
class EvidenceCollectionScreen extends StatefulWidget {
  final List<EvidenceFileModel>? initialEvidences;
  final bool autoFetch;
  final PlatformFile? initialSelectedFile;

  final List<dynamic>? initialAudits;
  final List<dynamic>? initialSystems;

  const EvidenceCollectionScreen({
    super.key,
    this.initialEvidences,
    this.autoFetch = true,
    this.initialSelectedFile,
    this.initialAudits,
    this.initialSystems,
  });

  @override
  State<EvidenceCollectionScreen> createState() => _EvidenceCollectionScreenState();
}

class _EvidenceCollectionScreenState extends State<EvidenceCollectionScreen> {
  // Lista de evidencias forenses reales obtenidas de la base de datos
  late List<EvidenceFileModel> _evidenceFiles;
  bool _isLoading = false;
  String? _errorMessage;

  // Variables de estado para los catálogos reales de PostgreSQL
  List<dynamic> availableAudits = [];
  List<dynamic> availableSystems = [];
  String? selectedAuditId;
  String? selectedSystemId;

  // Catálogos mock para pruebas offline o tests
  static const List<Map<String, dynamic>> defaultMockAudits = [
    {
      'id': '5522bb97-dc24-4416-8500-e8b0deaf8180',
      'audit_code': 'AUD-2026-I',
      'title': 'Auditoría Integral de Planillas y Asistencia',
      'audit_status': 'Borrador',
    },
    {
      'id': '6a7b3c2e-1f9d-4e5a-6b7c-8d9e0f1a2b3c',
      'audit_code': 'AUD-2026-001',
      'title': 'Revisión de Planillas CAS Semestre I (2026)',
      'audit_status': 'En Proceso',
    },
    {
      'id': '7b8c9d0e-2a3b-4c5d-6e7f-8a9b0c1d2e3f',
      'audit_code': 'AUD-2026-002',
      'title': 'Auditoría de Control Biométrico y Asistencia',
      'audit_status': 'Finalizado',
    },
  ];

  static const List<Map<String, dynamic>> defaultMockSystems = [
    {
      'id': '6274390a-90e0-4be3-b8d3-57e3da09e287',
      'system_name': 'SIAF - Módulo de Planillas',
      'database_engine': 'PostgreSQL',
    },
    {
      'id': '8c9d0e1f-2a3b-4c5d-6e7f-8a9b0c1d2e3f',
      'system_name': 'Sistema Biométrico ZKTeco',
      'database_engine': 'SQL Server',
    },
    {
      'id': '9d0e1f2a-3b4c-5d6e-7f8a-9b0c1d2e3f4a',
      'system_name': 'SIGA - Gestión Administrativa',
      'database_engine': 'Oracle',
    },
  ];

  DateTime _extractionDateTime = DateTime.now().subtract(const Duration(hours: 4));
  final TextEditingController _providerOfficialController = TextEditingController(
    text: 'Ing. Carlos Mendoza (Subgerente de TI)',
  );

  // Variable de estado para archivo real seleccionado del sistema operativo
  PlatformFile? selectedFile;
  bool _isDragging = false;

  @override
  void initState() {
    super.initState();
    selectedFile = widget.initialSelectedFile;

    availableAudits = widget.initialAudits != null
        ? List.from(widget.initialAudits!)
        : (widget.autoFetch ? [] : List.from(defaultMockAudits));

    availableSystems = widget.initialSystems != null
        ? List.from(widget.initialSystems!)
        : (widget.autoFetch ? [] : List.from(defaultMockSystems));

    if (availableAudits.isNotEmpty) {
      selectedAuditId = availableAudits.first['id']?.toString();
    }
    if (availableSystems.isNotEmpty) {
      selectedSystemId = availableSystems.first['id']?.toString();
    }

    // Inicializar lista de evidencias
    _evidenceFiles = widget.initialEvidences != null
        ? List.from(widget.initialEvidences!)
        : [];

    // Consumir datos reales desde PostgreSQL vía FastAPI si está en modo autoFetch
    if (widget.autoFetch && widget.initialEvidences == null) {
      _isLoading = true;
      _fetchAllData();
    } else {
      _isLoading = false;
    }
  }

  @override
  void dispose() {
    _providerOfficialController.dispose();
    super.dispose();
  }

  /// Tarea 2: Realiza tres peticiones GET simultáneas a FastAPI con JWT:
  /// 1. /api/v1/evidences (Lista de archivos de evidencias forenses)
  /// 2. /api/v1/audits (Expedientes de auditoría para el dropdown)
  /// 3. /api/v1/inventory (Sistemas de inventario auditados para el dropdown)
  Future<void> _fetchAllData() async {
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
            content: Text('Sesión no autenticada. Inicie sesión para ver las evidencias.'),
            backgroundColor: Color(0xFFD32F2F),
            duration: Duration(seconds: 4),
          ),
        );
        return;
      }

      final headers = {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      };

      // Peticiones simultáneas a FastAPI mediante Future.wait
     final activeAuditId = selectedAuditId ?? AuditSessionProvider.instance.activeAuditId;
      final evidencesUrl = (activeAuditId != null && activeAuditId.isNotEmpty)
          ? '${ApiConfig.apiV1}/evidences?audit_id=$activeAuditId'
          : '${ApiConfig.apiV1}/evidences';

      // Peticiones simultáneas a FastAPI mediante Future.wait
      final responses = await Future.wait([
        http.get(Uri.parse(evidencesUrl), headers: headers),
        http.get(Uri.parse('${ApiConfig.apiV1}/audits'), headers: headers),
        http.get(Uri.parse('${ApiConfig.apiV1}/inventory'), headers: headers),
      ]);

      final evRes = responses[0];
      final auditsRes = responses[1];
      final invRes = responses[2];

      if (!mounted) return;

      // 1. Evidencias forenses (filtradas por expediente)
      if (evRes.statusCode == 200) {
        final List<dynamic> jsonList = json.decode(utf8.decode(evRes.bodyBytes));
        _evidenceFiles = jsonList
            .map((e) => EvidenceFileModel.fromJson(e as Map<String, dynamic>))
            .toList();
      }

      // 1. Evidencias forenses (filtradas por expediente)
      if (evRes.statusCode == 200) {
        final List<dynamic> jsonList = json.decode(utf8.decode(evRes.bodyBytes));
        _evidenceFiles = jsonList
            .map((e) => EvidenceFileModel.fromJson(e as Map<String, dynamic>))
            .toList();

        // Restaurar la evidencia más reciente en sesión para que el Módulo 4 no pida resubir tras recargar
        if (_evidenceFiles.isNotEmpty) {
          EvidenceSessionService.setEvidence(
            evidenceId: _evidenceFiles.first.id,
            fileName: _evidenceFiles.first.fileName,
          );
        }
      }

      // 2. Expedientes de Auditoría (availableAudits)
      if (auditsRes.statusCode == 200) {
        final List<dynamic> list = json.decode(utf8.decode(auditsRes.bodyBytes));
        availableAudits = list;
        if (availableAudits.isNotEmpty) {
          final sessionAuditId = AuditSessionProvider.instance.activeAuditId;
          if (selectedAuditId == null || !availableAudits.any((a) => a['id']?.toString() == selectedAuditId)) {
            if (sessionAuditId != null && availableAudits.any((a) => a['id']?.toString() == sessionAuditId)) {
              selectedAuditId = sessionAuditId;
            } else {
              selectedAuditId = availableAudits.first['id']?.toString();
            }
          }
        }
      }

      // 2. Expedientes de Auditoría (availableAudits)
      if (auditsRes.statusCode == 200) {
        final List<dynamic> list = json.decode(utf8.decode(auditsRes.bodyBytes));
        availableAudits = list;
        if (availableAudits.isNotEmpty) {
          if (selectedAuditId == null || !availableAudits.any((a) => a['id']?.toString() == selectedAuditId)) {
            selectedAuditId = availableAudits.first['id']?.toString();
          }
        }
      }

      // 3. Sistemas de Inventario (availableSystems)
      if (invRes.statusCode == 200) {
        final List<dynamic> list = json.decode(utf8.decode(invRes.bodyBytes));
        availableSystems = list;
        if (availableSystems.isNotEmpty) {
          if (selectedSystemId == null || !availableSystems.any((s) => s['id']?.toString() == selectedSystemId)) {
            selectedSystemId = availableSystems.first['id']?.toString();
          }
        }
      }

      setState(() {
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Error de conexión al sincronizar con PostgreSQL: $e';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error de red al consultar el servidor: $e'),
          backgroundColor: const Color(0xFFD32F2F),
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  /// Alias para refrescar datos desde la tabla
  Future<void> _fetchEvidences() => _fetchAllData();

  // --- KPIS DE INTEGRIDAD Y CADENA DE CUSTODIA ---
  int get _totalUploadedFiles => _evidenceFiles.length;

  int get _totalRecordsProcessed {
    return _evidenceFiles.fold(0, (sum, item) => sum + item.totalRecords);
  }

  int get _integrityAlertsCount {
    return _evidenceFiles.where((item) => item.hasIntegrityAlert).length;
  }

  // Formateador numérico para miles
  String _formatNumber(int number) {
    return number.toString().replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (Match m) => '${m[1]},',
        );
  }

  // Formateador de fecha/hora para auditoría forense (convierte UTC a hora local)
  String _formatDateTime(DateTime dt) {
    final local = dt.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final year = local.year.toString();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$day/$month/$year $hour:$minute hrs';
  }

  /// Permite al auditor seleccionar archivos reales del sistema operativo
  /// Seguridad Forense: Restringe la selección estrictamente a formatos .csv y .xlsx
  Future<void> _pickFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv', 'xlsx'],
        withData: true,
      );

      if (result != null && result.files.isNotEmpty) {
        setState(() {
          selectedFile = result.files.first;
          _isDragging = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al seleccionar archivo del sistema: $e'),
          backgroundColor: const Color(0xFFD32F2F),
        ),
      );
    }
  }

  // Selector interactivo de fecha y hora forense
  Future<void> _selectExtractionDateTime() async {
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: _extractionDateTime,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      helpText: 'Seleccionar Fecha de Extracción Real',
      cancelText: 'Cancelar',
      confirmText: 'Siguiente (Hora)',
    );

    if (!mounted || pickedDate == null) return;

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_extractionDateTime),
      helpText: 'Seleccionar Hora de Extracción',
      cancelText: 'Cancelar',
      confirmText: 'Guardar',
    );

    if (!mounted || pickedTime == null) return;

    setState(() {
      _extractionDateTime = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        pickedTime.hour,
        pickedTime.minute,
      );
    });
  }

  // Copia el hash SHA-256 al portapapeles y despliega confirmación
  void _copyHashToClipboard(String fullHash) {
    Clipboard.setData(ClipboardData(text: fullHash));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle_outline, color: Colors.white),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Firma SHA-256 copiada al portapapeles:\n$fullHash',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF1B5E20),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
      ),
    );
  }

  // Modal: Inspección Forense de la Estructura del Archivo
  void _showStructureModal(EvidenceFileModel item) {
    showDialog(
      context: context,
      builder: (dialogCtx) {
        final theme = Theme.of(dialogCtx);
        final isDark = theme.brightness == Brightness.dark;

        return AlertDialog(
          backgroundColor: theme.colorScheme.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: isDark ? 0.25 : 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.schema, color: theme.colorScheme.primary, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Estructura Forense: ${item.fileName}',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 580,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildDetailRow('Expediente:', item.auditCode, Icons.folder_shared),
                  _buildDetailRow('Sistema Origen:', item.systemOrigin, Icons.storage),
                  _buildDetailRow('Custodio / Emisor:', item.providerOfficial, Icons.badge),
                  _buildDetailRow(
                    'Fecha de Depósito:',
                    _formatDateTime(DateTime.parse(item.createdAt.toIso8601String()).toLocal()),
                    Icons.schedule,
                  ),
                  _buildDetailRow('Codificación:', item.encoding, Icons.code),
                  _buildDetailRow(
                    'Registros Procesados:',
                    '${_formatNumber(item.totalRecords)} válidos (${item.corruptRecords} corruptos)',
                    Icons.format_list_numbered,
                  ),
                  const Divider(height: 24),
                  const Text(
                    'Cabeceras y Metadatos Detectados:',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const SizedBox(height: 8),
                  if (item.schemaColumns.isNotEmpty)
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: item.schemaColumns.map((col) {
                        final isAlert = col.contains('Faltante');
                        return Chip(
                          label: Text(
                            col,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isAlert ? Colors.redAccent : (isDark ? Colors.white : Colors.black87),
                            ),
                          ),
                          backgroundColor: isAlert
                              ? (isDark ? const Color(0xFF3E1010) : const Color(0xFFFFEBEE))
                              : (isDark ? const Color(0xFF2C2C2C) : const Color(0xFFEFEFEF)),
                          side: BorderSide(
                            color: isAlert ? Colors.redAccent : Colors.transparent,
                          ),
                        );
                      }).toList(),
                    )
                  else
                    Text(
                      'Cabeceras estándar detectadas (DNI, Nombres, Régimen, Remuneración, Retenciones)',
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                      ),
                    ),
                  const SizedBox(height: 16),
                  const Text(
                    'Firma Hash SHA-256 Inmutable:',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1E1E1E) : const Color(0xFFF5F5F5),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: isDark ? AppTheme.darkOutline : const Color(0xFFD6D6D6)),
                    ),
                    child: SelectableText(
                      item.sha256Hash,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: const Text('Cerrar'),
            ),
            FilledButton.icon(
              onPressed: () {
                _copyHashToClipboard(item.sha256Hash);
                Navigator.of(dialogCtx).pop();
              },
              icon: const Icon(Icons.copy, size: 16),
              label: const Text('Copiar SHA-256'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildDetailRow(String label, String value, IconData icon) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: Colors.grey),
          const SizedBox(width: 8),
          SizedBox(
            width: 140,
            child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          ),
          Expanded(
            child: Text(value, style: const TextStyle(fontSize: 13)),
          ),
        ],
      ),
    );
  }

  /// Verifica si el expediente maestro de la evidencia está en estado "Borrador".
  /// Si el expediente está en ejecución ("En Proceso", "Finalizado", etc.), se bloquea
  /// la eliminación para cumplir con la Cadena de Custodia (ISO/IEC 27037).
  bool _isMasterAuditDraft(EvidenceFileModel item) {
    // 1. Si la evidencia contiene directamente el estado del expediente
    if (item.auditStatus != null && item.auditStatus!.trim().isNotEmpty) {
      final s = item.auditStatus!.trim().toLowerCase();
      if (s != 'borrador' && s != 'draft') {
        return false;
      }
    }

    // 2. Buscar en availableAudits por id o audit_code del expediente de la evidencia
    if (availableAudits.isNotEmpty) {
      for (final a in availableAudits) {
        if (a is Map) {
          final id = a['id']?.toString();
          final code = a['audit_code']?.toString();
          if ((item.auditId.isNotEmpty && id == item.auditId) ||
              (item.auditCode.isNotEmpty && code == item.auditCode)) {
            final rawStatus = (a['audit_status'] ?? a['status'] ?? '').toString().trim().toLowerCase();
            if (rawStatus.isNotEmpty && rawStatus != 'borrador' && rawStatus != 'draft') {
              return false;
            }
            break;
          }
        }
      }
    }

    // 3. Verificar el estado del expediente maestro actualmente seleccionado en el módulo si aplica
    if (selectedAuditId != null && availableAudits.isNotEmpty) {
      for (final a in availableAudits) {
        if (a is Map && a['id']?.toString() == selectedAuditId) {
          final rawStatus = (a['audit_status'] ?? a['status'] ?? '').toString().trim().toLowerCase();
          if (rawStatus.isNotEmpty && rawStatus != 'borrador' && rawStatus != 'draft') {
            return false;
          }
          break;
        }
      }
    }

    return true;
  }

  // Eliminar evidencia digital con confirmación y validación de custodia
  void _confirmDeleteEvidence(EvidenceFileModel item) {
    if (!_isMasterAuditDraft(item)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Row(
            children: [
              Icon(Icons.lock_outline, color: Colors.white),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Bloqueo Forense: La eliminación está deshabilitada porque el expediente ya se encuentra en ejecución.',
                ),
              ),
            ],
          ),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('¿Eliminar Evidencia Digital?'),
        content: Text(
          'Se revocarán los registros del archivo "${item.fileName}" y su firma digital SHA-256 de la cadena de custodia activa.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              Navigator.of(dialogCtx).pop();
              await _deleteEvidenceFromBackend(item);
            },
            child: const Text('Confirmar Eliminación'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteEvidenceFromBackend(EvidenceFileModel item) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwt_token') ?? await AuthService.getToken();
      if (token != null && token.isNotEmpty) {
        final res = await http.delete(
          Uri.parse('${ApiConfig.apiV1}/evidences/${item.id}'),
          headers: {'Authorization': 'Bearer $token'},
        );
        if (res.statusCode == 400) {
          final errorData = json.decode(utf8.decode(res.bodyBytes));
          final detail = errorData['detail']?.toString() ??
              'Violación de Cadena de Custodia: No se pueden eliminar evidencias de un expediente activo o finalizado.';
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Row(
                  children: [
                    const Icon(Icons.shield_outlined, color: Colors.white),
                    const SizedBox(width: 10),
                    Expanded(child: Text(detail)),
                  ],
                ),
                backgroundColor: Colors.redAccent,
              ),
            );
          }
          return;
        }
      }
    } catch (_) {}

    setState(() {
      _evidenceFiles.removeWhere((e) => e.id == item.id);
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Evidencia "${item.fileName}" eliminada de la custodia.'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  // Validar y firmar nueva evidencia (persiste en FastAPI y actualiza la lista)
  // Validar y firmar nueva evidencia (persiste en FastAPI y actualiza la lista)
  Future<void> _signAndValidateEvidence() async {
    if (selectedFile == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.white),
              SizedBox(width: 10),
              Expanded(
                child: Text('Por favor adjunte un documento (.csv o .xlsx) antes de validar.'),
              ),
            ],
          ),
          backgroundColor: Color(0xFFD32F2F),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 4),
        ),
      );
      return;
    }

    final realFileName = selectedFile!.name;
    final realFileSizeMb = selectedFile!.size / (1024 * 1024);

    // Persistir formalmente en PostgreSQL vía endpoint multipart /upload
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwt_token') ?? await AuthService.getToken();
      if (token != null && token.isNotEmpty) {
        final request = http.MultipartRequest(
          'POST',
          Uri.parse('${ApiConfig.apiV1}/evidences/upload'),
        );
        request.headers['Authorization'] = 'Bearer $token';
        request.fields['audit_id'] = selectedAuditId ?? '5522bb97-dc24-4416-8500-e8b0deaf8180';
        if (selectedSystemId != null) {
          request.fields['inventory_system_id'] = selectedSystemId!;
        }

        if (selectedFile!.bytes != null) {
          request.files.add(
            http.MultipartFile.fromBytes(
              'file',
              selectedFile!.bytes!,
              filename: realFileName,
            ),
          );
        } else if (selectedFile!.path != null) {
          request.files.add(
            await http.MultipartFile.fromPath(
              'file',
              selectedFile!.path!,
              filename: realFileName,
            ),
          );
        }

        final streamedRes = await request.send();
        final res = await http.Response.fromStream(streamedRes);

        if (res.statusCode == 201) {
          final resData = json.decode(utf8.decode(res.bodyBytes));
          final realRecords = resData['total_records'] ?? 0;
          final uploadedEvidenceId = resData['id']?.toString();
          if (uploadedEvidenceId != null && uploadedEvidenceId.isNotEmpty) {
            EvidenceSessionService.setEvidence(
              evidenceId: uploadedEvidenceId,
              fileName: realFileName,
            );
          }
          await _fetchEvidences();
          if (mounted) {
            setState(() {
              selectedFile = null;
            });
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Evidencia "$realFileName" ($realRecords registros reales) firmada y depositada en PostgreSQL.'),
                backgroundColor: const Color(0xFF1B5E20),
                behavior: SnackBarBehavior.floating,
                duration: const Duration(seconds: 4),
              ),
            );
          }
          return;
        } else {
          final errData = json.decode(utf8.decode(res.bodyBytes));
          final detail = errData['detail']?.toString() ?? 'No se pudo cargar la evidencia (${res.statusCode}).';
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(detail),
                backgroundColor: const Color(0xFFD32F2F),
                behavior: SnackBarBehavior.floating,
                duration: const Duration(seconds: 4),
              ),
            );
          }
          return;
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error de conexión al subir evidencia: $e'),
            backgroundColor: const Color(0xFFD32F2F),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  // --- CONSTRUCCIÓN DE LA INTERFAZ DE USUARIO ---
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // Estado de carga global mientras se descargan las evidencias, expedientes e inventario de PostgreSQL
    if (_isLoading) {
      return Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(color: theme.colorScheme.primary),
              const SizedBox(height: 18),
              Text(
                'Consultando evidencias en PostgreSQL...',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Cabecera Institucional
            _buildScreenHeader(theme, isDark),
            const SizedBox(height: 24),

            // 1. KPIs Superiores de Integridad Forense
            _buildIntegrityKpisSection(theme, isDark),
            const SizedBox(height: 28),

            // 2. Formulario de Carga Estricto (Cadena de Custodia)
            _buildStrictUploadForm(theme, isDark),
            const SizedBox(height: 28),

            // 3. Tabla de Historial Forense (100% Responsiva con datos de PostgreSQL)
            _buildForensicTableCard(theme, isDark),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  /// Cabecera de la Pantalla Forense
  Widget _buildScreenHeader(ThemeData theme, bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppTheme.darkOutline : const Color(0xFFE0E0E0),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary.withValues(alpha: isDark ? 0.25 : 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'MÓDULO 3',
                        style: TextStyle(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        'Cadena de Custodia Forense • ISO/IEC 27037',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Módulo 3: Recolección de Evidencias',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Municipalidad Distrital de Nueva Cajamarca • Ingesta, validación de formato y firma criptográfica SHA-256',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface,
                        fontWeight: FontWeight.w500,
                      ),
                ),
              ],
            ),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.fingerprint, size: 18),
            label: const Text('Custodia Inmutable'),
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Evidencias protegidas con hash SHA-256 según norma técnica forense.'),
                  duration: Duration(seconds: 3),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  /// 1. KPIs Superiores de Integridad (Row de Cards):
  /// - Total de Archivos Subidos
  /// - Registros Procesados (total de filas leídas en el sistema)
  /// - Alertas de Integridad (Contador rojo para archivos con formato corrupto o columnas faltantes)
  Widget _buildIntegrityKpisSection(ThemeData theme, bool isDark) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isSmall = constraints.maxWidth < 900;

        final kpiCards = [
          _buildKpiCard(
            title: 'Total de Archivos Subidos',
            value: '$_totalUploadedFiles',
            subtitle: 'Evidencias digitales incorporadas',
            icon: Icons.file_present_outlined,
            accentColor: const Color(0xFF1976D2),
            isDark: isDark,
          ),
          _buildKpiCard(
            title: 'Registros Procesados',
            value: _formatNumber(_totalRecordsProcessed),
            subtitle: 'Total de filas leídas y analizadas',
            icon: Icons.table_rows_outlined,
            accentColor: const Color(0xFF2E7D32),
            isDark: isDark,
          ),
          _buildKpiCard(
            title: 'Alertas de Integridad',
            value: '$_integrityAlertsCount',
            subtitle: _integrityAlertsCount == 0
                ? 'Integridad verificada al 100%'
                : 'Archivos corruptos o con anomalías',
            icon: Icons.warning_amber_rounded,
            accentColor: _integrityAlertsCount > 0 ? const Color(0xFFD32F2F) : const Color(0xFF757575),
            isDark: isDark,
            isAlert: _integrityAlertsCount > 0,
          ),
        ];

        if (isSmall) {
          return Column(
            children: kpiCards
                .map((card) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: card,
                    ))
                .toList(),
          );
        }

        return Row(
          children: kpiCards
              .map((card) => Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: card,
                    ),
                  ))
              .toList(),
        );
      },
    );
  }

  Widget _buildKpiCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
    required bool isDark,
    bool isAlert = false,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isAlert
            ? (isDark ? const Color(0xFF381010) : const Color(0xFFFFEBEE))
            : Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isAlert
              ? const Color(0xFFEF5350)
              : (isDark ? AppTheme.darkOutline : const Color(0xFFE0E0E0)),
          width: isAlert ? 2 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: isAlert
                ? const Color(0xFFEF5350).withValues(alpha: 0.15)
                : Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: isAlert
                        ? (isDark ? const Color(0xFFFF8A80) : const Color(0xFFC62828))
                        : (isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: isDark ? 0.25 : 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: accentColor, size: 22),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            value,
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: isAlert
                  ? (isDark ? const Color(0xFFFF8A80) : const Color(0xFFB71C1C))
                  : (isDark ? Colors.white : Colors.black87),
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: isAlert
                  ? (isDark ? const Color(0xFFFFAB91) : const Color(0xFFD32F2F))
                  : (isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary),
            ),
          ),
        ],
      ),
    );
  }

  /// 2. Formulario de Carga Estricto (Cadena de Custodia):
  /// - DropdownButton para seleccionar el Expediente de Auditoría
  /// - DropdownButton para seleccionar el Sistema de Origen
  /// - Metadatos Forenses: Fecha/hora de Extracción Real + Funcionario que entregó la data
  /// - Zona Drag & Drop visualmente restringida ("Formatos permitidos: .CSV, .XLSX")
  /// - Botón: "Validar Estructura y Firmar Evidencia"
  Widget _buildStrictUploadForm(ThemeData theme, bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: theme.colorScheme.primary.withValues(alpha: isDark ? 0.35 : 0.45),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: theme.colorScheme.primary.withValues(alpha: isDark ? 0.08 : 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: isDark ? 0.25 : 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.security, color: theme.colorScheme.primary, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Formulario de Ingesta & Cadena de Custodia Forense',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Registre la procedencia formal y garantice la inmutabilidad de la evidencia pericial.',
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const Divider(height: 1),
          const SizedBox(height: 20),

          // Fila 1: Dropdown Expediente y Dropdown Sistema de Origen mapeados dinámicamente con PostgreSQL
          LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 800;

              final expedienteDropdown = DropdownButtonFormField<String>(
                key: ValueKey('audit_dropdown_$selectedAuditId'),
                initialValue: selectedAuditId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Expediente de Auditoría *',
                  prefixIcon: Icon(Icons.folder_shared_outlined),
                ),
                items: availableAudits.map<DropdownMenuItem<String>>((audit) {
                  final id = audit['id']?.toString() ?? '';
                  final code = audit['audit_code']?.toString() ?? 'AUD';
                  final title = audit['title']?.toString() ?? '';
                  final label = title.isNotEmpty ? '$code - $title' : code;
                  return DropdownMenuItem<String>(
                    value: id,
                    child: Text(label, style: const TextStyle(fontSize: 15), overflow: TextOverflow.ellipsis),
                  );
                }).toList(),
                onChanged: (val) {
                  if (val != null) {
                    setState(() => selectedAuditId = val);
                    _fetchEvidences();
                  }
                },
              );

              final sistemaDropdown = DropdownButtonFormField<String>(
                key: ValueKey('system_dropdown_$selectedSystemId'),
                initialValue: selectedSystemId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Sistema de Origen *',
                  prefixIcon: Icon(Icons.storage_outlined),
                ),
                items: availableSystems.map<DropdownMenuItem<String>>((sys) {
                  final id = sys['id']?.toString() ?? '';
                  final name = sys['system_name']?.toString() ?? 'Sistema TI';
                  final engine = sys['database_engine']?.toString();
                  final label = engine != null && engine.isNotEmpty ? '$name ($engine)' : name;
                  return DropdownMenuItem<String>(
                    value: id,
                    child: Text(label, style: const TextStyle(fontSize: 15), overflow: TextOverflow.ellipsis),
                  );
                }).toList(),
                onChanged: (val) {
                  if (val != null) setState(() => selectedSystemId = val);
                },
              );

              if (isNarrow) {
                return Column(
                  children: [
                    expedienteDropdown,
                    const SizedBox(height: 16),
                    sistemaDropdown,
                  ],
                );
              }

              return Row(
                children: [
                  Expanded(child: expedienteDropdown),
                  const SizedBox(width: 16),
                  Expanded(child: sistemaDropdown),
                ],
              );
            },
          ),
          const SizedBox(height: 18),

          // Fila 2: Metadatos Forenses (Fecha/Hora de Extracción Real + Funcionario que entregó la data)
          LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 800;

              final fechaExtraccionField = InkWell(
                onTap: _selectExtractionDateTime,
                borderRadius: BorderRadius.circular(12),
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Fecha de Extracción Real *',
                    prefixIcon: Icon(Icons.calendar_today_outlined),
                    suffixIcon: Icon(Icons.access_time),
                  ),
                  child: Text(
                    '${_extractionDateTime.day.toString().padLeft(2, '0')}/${_extractionDateTime.month.toString().padLeft(2, '0')}/${_extractionDateTime.year} - ${_extractionDateTime.hour.toString().padLeft(2, '0')}:${_extractionDateTime.minute.toString().padLeft(2, '0')} hrs',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                ),
              );

              final funcionarioField = TextFormField(
                controller: _providerOfficialController,
                style: const TextStyle(fontSize: 15),
                decoration: const InputDecoration(
                  labelText: 'Funcionario que entregó la data *',
                  hintText: 'Ej. Ing. Carlos Mendoza (Subgerente de TI)',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
              );

              if (isNarrow) {
                return Column(
                  children: [
                    fechaExtraccionField,
                    const SizedBox(height: 16),
                    funcionarioField,
                  ],
                );
              }

              return Row(
                children: [
                  Expanded(child: fechaExtraccionField),
                  const SizedBox(width: 16),
                  Expanded(child: funcionarioField),
                ],
              );
            },
          ),
          const SizedBox(height: 22),

          // Zona Drag & Drop visualmente restringida
          _buildDragAndDropZone(theme, isDark),
          const SizedBox(height: 22),

          // Botón Destacado: "Validar Estructura y Firmar Evidencia"
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              FilledButton.icon(
                onPressed: _signAndValidateEvidence,
                style: FilledButton.styleFrom(
                  backgroundColor: theme.colorScheme.primary,
                  padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(Icons.verified_user_outlined, size: 20),
                label: const Text(
                  'Validar Estructura y Firmar Evidencia',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Zona Drag & Drop / Selección de Archivo con FilePicker del sistema operativo
  Widget _buildDragAndDropZone(ThemeData theme, bool isDark) {
    final hasFile = selectedFile != null;
    final realFileName = selectedFile?.name ?? '';
    final realFileSizeMb = hasFile ? (selectedFile!.size / (1024 * 1024)) : 0.0;

    return InkWell(
      onTap: _pickFile,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
        decoration: BoxDecoration(
          color: hasFile
              ? (isDark ? const Color(0xFF1B2E1B) : const Color(0xFFF1F8F1))
              : (_isDragging
                  ? theme.colorScheme.primary.withValues(alpha: isDark ? 0.2 : 0.08)
                  : (isDark ? const Color(0xFF222222) : const Color(0xFFF9FBF9))),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: hasFile
                ? (isDark ? Colors.greenAccent : const Color(0xFF2E7D32))
                : (_isDragging
                    ? theme.colorScheme.primary
                    : (isDark ? AppTheme.darkOutline : const Color(0xFFBDBDBD))),
            width: 2,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: hasFile
                    ? Colors.green.withValues(alpha: isDark ? 0.25 : 0.12)
                    : theme.colorScheme.primary.withValues(alpha: isDark ? 0.25 : 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                hasFile ? Icons.check_circle_outline : Icons.cloud_upload_outlined,
                size: 42,
                color: hasFile
                    ? (isDark ? Colors.greenAccent : const Color(0xFF2E7D32))
                    : theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              hasFile
                  ? 'Archivo seleccionado del sistema operativo'
                  : 'Arrastre su archivo de auditoría aquí o haga clic para examinar',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            // TEXTO REQUERIDO: "Formatos permitidos: .CSV, .XLSX"
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF2E2E2E) : const Color(0xFFEEEEEE),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'Formatos permitidos: .CSV, .XLSX',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                ),
              ),
            ),
            // Si selectedFile tiene datos, renderiza el "Chip" verde mostrando nombre real y tamaño en MB
            if (hasFile) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1B3600) : const Color(0xFFE8F5E9),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isDark ? Colors.greenAccent : const Color(0xFFA5D6A7),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      realFileName.toLowerCase().endsWith('.csv')
                          ? Icons.table_chart_outlined
                          : Icons.description_outlined,
                      color: isDark ? Colors.greenAccent : const Color(0xFF1B5E20),
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        '$realFileName (${realFileSizeMb.toStringAsFixed(2)} MB)',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.greenAccent : const Color(0xFF1B5E20),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Tooltip(
                      message: 'Descartar archivo',
                      child: InkWell(
                        onTap: () {
                          setState(() {
                            selectedFile = null;
                          });
                        },
                        child: Icon(
                          Icons.cancel,
                          color: isDark ? Colors.greenAccent : const Color(0xFF2E7D32),
                          size: 18,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// 3. Tabla de Historial Forense (100% Responsiva):
  /// LayoutBuilder > SingleChildScrollView (horizontal) > ConstrainedBox (minWidth: maxWidth) > DataTable
  /// Columnas: Archivo, Tamaño (MB), Registros, Fecha Depósito, Responsable (Auditor), Estado, Firma SHA-256, Acciones
  Widget _buildForensicTableCard(ThemeData theme, bool isDark) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppTheme.darkOutline : const Color(0xFFE0E0E0),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Cabecera superior de la tabla con botón de sincronización directa
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      const Icon(Icons.history_edu, size: 22),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          'Historial Forense de Evidencias Digitales (${_evidenceFiles.length})',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        icon: const Icon(Icons.refresh, size: 20),
                        tooltip: 'Sincronizar con PostgreSQL',
                        onPressed: _isLoading ? null : _fetchEvidences,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    'Cadena de Custodia Inmutable • SHA-256',
                    textAlign: TextAlign.end,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Estado de Carga con CircularProgressIndicator
          if (_isLoading)
            Container(
              height: 280,
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              alignment: Alignment.center,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(color: theme.colorScheme.primary),
                  const SizedBox(height: 16),
                  Text(
                    'Consultando evidencias en PostgreSQL...',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                    ),
                  ),
                ],
              ),
            )
          // Mensaje amigable de "Sin datos" o error
          else if (_evidenceFiles.isEmpty)
            _buildEmptyStateCard(theme, isDark)
          // Contenido responsivo con LayoutBuilder
          else
            LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: constraints.maxWidth),
                    child: DataTable(
                      horizontalMargin: 20,
                      columnSpacing: 24,
                      headingRowHeight: 52,
                      dataRowMinHeight: 64,
                      dataRowMaxHeight: 68,
                      headingRowColor: WidgetStateProperty.all(
                        isDark ? const Color(0xFF262626) : const Color(0xFFF7F7F7),
                      ),
                      headingTextStyle: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurface,
                      ),
                      columns: const [
                        DataColumn(label: Text('Archivo')),
                        DataColumn(label: Text('Tamaño (MB)')),
                        DataColumn(label: Text('Registros')),
                        DataColumn(label: Text('Fecha Depósito')),
                        DataColumn(label: Text('Responsable (Auditor)')),
                        DataColumn(label: Text('Estado')),
                        DataColumn(label: Text('Firma SHA-256')),
                        DataColumn(label: Text('Acciones')),
                      ],
                      rows: _evidenceFiles.map((item) {
                        return DataRow(
                          cells: [
                            // 1. Archivo (file_name + origen)
                            DataCell(
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        item.fileName.endsWith('.csv') ? Icons.table_chart_outlined : Icons.description_outlined,
                                        size: 18,
                                        color: theme.colorScheme.primary,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        item.fileName,
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${item.auditCode} • ${item.systemOrigin}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            // 2. Tamaño (MB)
                            DataCell(
                              Text(
                                item.fileSizeMb > 0
                                    ? '${item.fileSizeMb.toStringAsFixed(2)} MB'
                                    : '${((item.totalRecords * 1.5) / 1024).toStringAsFixed(2)} MB',
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                              ),
                            ),

                            // 3. total_records (Total Registros Leídos)
                            DataCell(
                              Text(
                                '${_formatNumber(item.totalRecords)} registros',
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                              ),
                            ),

                            // 4. created_at formateada (Fecha de Depósito convertida de UTC a hora local)
                            DataCell(
                              Text(
                                _formatDateTime(DateTime.parse(item.createdAt.toIso8601String()).toLocal()),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                                ),
                              ),
                            ),

                            // 5. Responsable (Auditor)
                            DataCell(
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const CircleAvatar(
                                    radius: 12,
                                    backgroundColor: Color(0xFFE0E0E0),
                                    child: Icon(Icons.person, size: 14, color: Colors.black87),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(item.responsibleAuditor, style: const TextStyle(fontSize: 14)),
                                ],
                              ),
                            ),

                            // 6. Estado con Chips Semaforizados
                            DataCell(_buildStatusChip(item.status)),

                            // 7. Firma SHA-256 (primeros 8 caracteres + IconButton content_copy)
                            DataCell(
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: isDark ? const Color(0xFF2C2C2C) : const Color(0xFFF0F0F0),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: isDark ? AppTheme.darkOutline : const Color(0xFFD6D6D6),
                                      ),
                                    ),
                                    child: Text(
                                      '${item.shortHash}...',
                                      style: const TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.content_copy, size: 18),
                                    tooltip: 'Copiar firma SHA-256 completa',
                                    color: theme.colorScheme.primary,
                                    onPressed: () => _copyHashToClipboard(item.sha256Hash),
                                  ),
                                ],
                              ),
                            ),

                            // 8. Acciones: "Ver Estructura" y "Eliminar" (con Bloqueo Forense)
                            DataCell(
                              Builder(
                                builder: (cellContext) {
                                  final isDraft = _isMasterAuditDraft(item);
                                  return Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        icon: const Icon(Icons.schema, size: 20),
                                        tooltip: 'Ver Estructura Forense y Cabeceras',
                                        color: Colors.blueAccent,
                                        onPressed: () => _showStructureModal(item),
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.delete_outline, size: 20),
                                        tooltip: isDraft
                                            ? 'Eliminar Evidencia Digital'
                                            : 'Eliminación bloqueada (Expediente en ejecución)',
                                        color: isDraft ? Colors.redAccent : Colors.grey,
                                        onPressed: () {
                                          if (!isDraft) {
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              const SnackBar(
                                                content: Row(
                                                  children: [
                                                    Icon(Icons.lock_outline, color: Colors.white),
                                                    SizedBox(width: 10),
                                                    Expanded(
                                                      child: Text(
                                                        'Bloqueo Forense: La eliminación está deshabilitada porque el expediente ya se encuentra en ejecución.',
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                backgroundColor: Colors.redAccent,
                                              ),
                                            );
                                            return;
                                          }
                                          _confirmDeleteEvidence(item);
                                        },
                                      ),
                                    ],
                                  );
                                },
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

  /// Mensaje amigable de "Sin datos"
  Widget _buildEmptyStateCard(ThemeData theme, bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      alignment: Alignment.center,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            _errorMessage != null ? Icons.cloud_off_outlined : Icons.folder_open_outlined,
            size: 56,
            color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
          ),
          const SizedBox(height: 16),
          Text(
            _errorMessage != null ? 'Sin datos disponibles' : 'Sin datos de evidencias',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Text(
              _errorMessage ?? 'No se encontraron evidencias forenses depositadas en la base de datos PostgreSQL.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
              ),
            ),
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: _fetchEvidences,
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('Reintentar sincronización'),
          ),
        ],
      ),
    );
  }

  /// Chips Semaforizados según requerimiento:
  /// - Amarillo = Cargado
  /// - Azul = Procesando
  /// - Verde = Verificado
  /// - Rojo = Error de Formato
  Widget _buildStatusChip(String status) {
    Color bg;
    Color border;
    Color text;
    IconData icon;

    switch (status) {
      case 'Cargado':
        bg = const Color(0xFFFFF8E1);
        border = const Color(0xFFFFB300);
        text = const Color(0xFFF57F17);
        icon = Icons.upload_file;
        break;
      case 'Procesando':
        bg = const Color(0xFFE3F2FD);
        border = const Color(0xFF2196F3);
        text = const Color(0xFF0D47A1);
        icon = Icons.sync;
        break;
      case 'Verificado':
        bg = const Color(0xFFE8F5E9);
        border = const Color(0xFF4CAF50);
        text = const Color(0xFF1B5E20);
        icon = Icons.verified_outlined;
        break;
      case 'Error de Formato':
      default:
        bg = const Color(0xFFFFEBEE);
        border = const Color(0xFFE53935);
        text = const Color(0xFFB71C1C);
        icon = Icons.error_outline;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border, width: 1.2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: text),
          const SizedBox(width: 5),
          Text(
            status,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: text,
            ),
          ),
        ],
      ),
    );
  }
}
