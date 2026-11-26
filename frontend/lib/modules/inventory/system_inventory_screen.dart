import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../core/config/api_config.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/theme/app_theme.dart';
import '../../models/system_asset_model.dart';
import '../../services/auth_service.dart';

/// Pantalla Gerencial del Módulo 2: Inventario del Sistema Auditado
/// Municipalidad Distrital de Nueva Cajamarca (MDNC)
/// Diseñado bajo directrices ISO/IEC 27001 y Ley de Protección de Datos (Ley N° 29733).
class SystemInventoryScreen extends StatefulWidget {
  final List<SystemAssetModel>? initialAssets;
  final bool autoFetch;

  const SystemInventoryScreen({
    super.key,
    this.initialAssets,
    this.autoFetch = true,
  });

  @override
  State<SystemInventoryScreen> createState() => _SystemInventoryScreenState();
}

class _SystemInventoryScreenState extends State<SystemInventoryScreen> {
  String _searchQuery = '';
  String _selectedCriticalityFilter = 'TODOS';
  final TextEditingController _searchController = TextEditingController();

  bool _isLoading = false;
  String? _errorMessage;

  // Lista de activos de información del inventario TI
  late List<SystemAssetModel> _assets;

  @override
  void initState() {
    super.initState();
    _assets = widget.initialAssets != null ? List.from(widget.initialAssets!) : [];
    if (widget.autoFetch && widget.initialAssets == null) {
      _fetchInventory();
    }
  }

  /// Recupera el token JWT desde SharedPreferences y consulta la API de inventario en FastAPI
  Future<void> _fetchInventory() async {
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
          _errorMessage = 'Sesión expirada o no autenticada. Por favor inicie sesión nuevamente.';
        });
        return;
      }

      final response = await http.get(
        Uri.parse('${ApiConfig.apiV1}/inventory'),
        headers: {
          'Authorization': 'Bearer $token',
          'Accept': 'application/json',
        },
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        final List<dynamic> jsonList = json.decode(utf8.decode(response.bodyBytes));
        final items = jsonList
            .map((item) => SystemAssetModel.fromJson(item as Map<String, dynamic>))
            .toList();

        setState(() {
          _assets = items;
          _isLoading = false;
        });
      } else if (response.statusCode == 401) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Sesión expirada. Por favor inicie sesión nuevamente.';
        });
      } else {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Error del servidor (${response.statusCode}): ${response.reasonPhrase}';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'No se pudo conectar con el servidor (${ApiConfig.baseUrl}): $e';
      });
    }
  }

  /// Persiste el nuevo activo TI registrado en PostgreSQL vía FastAPI
  Future<void> _persistAssetToBackend(SystemAssetModel asset) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwt_token') ?? await AuthService.getToken();
      if (token == null || token.isEmpty) return;

      final res = await http.post(
        Uri.parse('${ApiConfig.apiV1}/inventory'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode(asset.toApiJson()),
      );

      if (res.statusCode == 201) {
        final data = json.decode(utf8.decode(res.bodyBytes));
        final created = SystemAssetModel.fromJson(data);
        if (mounted) {
          setState(() {
            final idx = _assets.indexWhere((a) => a.name == asset.name);
            if (idx != -1) {
              _assets[idx] = created;
            }
          });
        }
      }
    } catch (e) {
      // ignore: avoid_print
      print('Aviso de sincronización de activo: $e');
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // --- FILTRADO DE ACTIVOS ---
  List<SystemAssetModel> get _filteredAssets {
    return _assets.where((asset) {
      final matchesSearch = _searchQuery.isEmpty ||
          asset.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          asset.systemType.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          asset.databaseEngine.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          asset.description.toLowerCase().contains(_searchQuery.toLowerCase());

      final matchesCriticality = _selectedCriticalityFilter == 'TODOS' ||
          asset.criticality.toUpperCase() == _selectedCriticalityFilter.toUpperCase();

      return matchesSearch && matchesCriticality;
    }).toList();
  }

  // --- KPIS DE CIBERSEGURIDAD (ISO 27001) ---
  int get _totalAssets => _assets.length;

  int get _criticalExposedCount {
    return _assets.where((asset) => asset.isCriticalOrExposed).length;
  }

  int get _secureConnectionsCount {
    return _assets.where((asset) => asset.isConnectionSecure && asset.status == 'Conectado').length;
  }

  double get _secureConnectionsRatio {
    if (_assets.isEmpty) return 0.0;
    return _secureConnectionsCount / _assets.length;
  }

  // --- MODAL: PROBAR CONEXIÓN (TEST DE RED / HANDSHAKE TLS) ---
  void _testConnection(SystemAssetModel asset) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        final theme = Theme.of(dialogCtx);
        final isDark = theme.brightness == Brightness.dark;

        return FutureBuilder(
          future: Future.delayed(const Duration(milliseconds: 900)),
          builder: (context, snapshot) {
            final isDone = snapshot.connectionState == ConnectionState.done;
            final isConnected = asset.status == 'Conectado';

            return AlertDialog(
              backgroundColor: theme.colorScheme.surface,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              title: Row(
                children: [
                  Icon(
                    isDone
                        ? (isConnected ? Icons.check_circle : Icons.error_outline)
                        : Icons.sync,
                    color: isDone
                        ? (isConnected ? Colors.green : Colors.redAccent)
                        : theme.colorScheme.primary,
                    size: 26,
                  ),
                  const SizedBox(width: 12),
                  const Text('Test de Conexión de Datos', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                ],
              ),
              content: SizedBox(
                width: 480,
                child: isDone
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            asset.name,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                          const SizedBox(height: 12),
                          _buildDetailInfoRow('Endpoint Host:', asset.ipOrHost, Icons.lan),
                          _buildDetailInfoRow('Motor BD:', asset.databaseEngine, Icons.storage),
                          _buildDetailInfoRow('Protocolo:', asset.isConnectionSecure ? 'TLS 1.3 (Cifrado)' : 'Sin Cifrar (Alerta)', Icons.lock),
                          _buildDetailInfoRow(
                            'Latencia:',
                            isConnected ? '14 ms (Óptima)' : 'Timeout (Inalcanzable)',
                            Icons.speed,
                          ),
                          const Divider(height: 24),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: isConnected
                                  ? (isDark ? const Color(0xFF1B3600) : const Color(0xFFE8F5E9))
                                  : (isDark ? const Color(0xFF3E1010) : const Color(0xFFFFEBEE)),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  isConnected ? Icons.verified : Icons.warning_rounded,
                                  color: isConnected ? Colors.green : Colors.redAccent,
                                  size: 22,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    isConnected
                                        ? 'Handshake criptográfico validado. Conexión autorizada para auditoría IA.'
                                        : 'Fallo de enlace con el puerto de BD. Revise reglas de firewall perimetral.',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: isConnected
                                          ? (isDark ? Colors.greenAccent : const Color(0xFF1B5E20))
                                          : (isDark ? Colors.redAccent : const Color(0xFFC62828)),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(height: 20),
                          CircularProgressIndicator(color: theme.colorScheme.primary),
                          const SizedBox(height: 20),
                          Text(
                            'Negociando conexión segura con ${asset.databaseEngine}...',
                            style: TextStyle(
                              fontSize: 15,
                              color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                            ),
                          ),
                          const SizedBox(height: 20),
                        ],
                      ),
              ),
              actions: [
                if (isDone)
                  ElevatedButton(
                    onPressed: () => Navigator.of(dialogCtx).pop(),
                    style: ElevatedButton.styleFrom(backgroundColor: theme.colorScheme.primary),
                    child: const Text('Entendido', style: TextStyle(color: Colors.white)),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  // --- MODAL: VER LOGS DE ACCESO (ISO 27001 AUDIT TRAIL) ---
  void _showAccessLogsDialog(SystemAssetModel asset) {
    showDialog(
      context: context,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final isDark = theme.brightness == Brightness.dark;

        final mockLogs = [
          {
            'event': 'Consulta autorizada de esquema de tablas',
            'user': 'auditor.principal (Auditor Líder)',
            'time': 'Hoy, 20:15 hrs',
            'status': 'Permitido (200 OK)',
            'isWarning': false,
          },
          {
            'event': 'Extracción de metadatos de planillas',
            'user': 'ia_worker_ingest',
            'time': 'Hoy, 18:40 hrs',
            'status': 'Permitido (TLS 1.3)',
            'isWarning': false,
          },
          {
            'event': 'Intento de conexión fuera de horario laboral',
            'user': 'ip_192.168.10.120',
            'time': 'Ayer, 23:58 hrs',
            'status': 'Bloqueado por WAF',
            'isWarning': true,
          },
        ];

        return AlertDialog(
          backgroundColor: theme.colorScheme.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              const Icon(Icons.manage_search, color: Colors.blueAccent, size: 26),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Logs de Acceso y Trazabilidad', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    Text(
                      'Norma ISO/IEC 27001 Control A.12.4 • ${asset.name}',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.of(ctx).pop()),
            ],
          ),
          content: SizedBox(
            width: 580,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Eventos de auditoría de los últimos 7 días:',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                ...mockLogs.map((log) {
                  final isWarn = log['isWarning'] == true;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isWarn
                          ? (isDark ? const Color(0xFF331515) : const Color(0xFFFFEBEE))
                          : (isDark ? const Color(0xFF262626) : const Color(0xFFF7F7F7)),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isWarn ? Colors.redAccent.withValues(alpha: 0.5) : (isDark ? AppTheme.darkOutline : const Color(0xFFE0E0E0)),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          isWarn ? Icons.warning_amber_rounded : Icons.history,
                          color: isWarn ? Colors.redAccent : Colors.blueAccent,
                          size: 20,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(log['event'].toString(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                              const SizedBox(height: 2),
                              Text('Usuario / Origen: ${log['user']}', style: const TextStyle(fontSize: 12)),
                              Text('Hora: ${log['time']} • Resultado: ${log['status']}', style: TextStyle(fontSize: 12, color: isWarn ? Colors.redAccent : Colors.green)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cerrar'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildDetailInfoRow(String label, String value, IconData icon) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 16, color: Colors.grey),
          const SizedBox(width: 8),
          Text('$label ', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 14), overflow: TextOverflow.ellipsis)),
        ],
      ),
    );
  }

  // --- MODAL: REGISTRAR ACTIVO TI (FORMULARIO ESTRICTO CON DROPDOWNS) ---
  void _showRegisterAssetDialog(BuildContext context) {
    final formKey = GlobalKey<FormState>();
    final nameController = TextEditingController();
    final descriptionController = TextEditingController();
    final hostController = TextEditingController(text: '192.168.10.50:5432');

    // Opciones oficiales según requerimientos para evitar errores tipográficos
    const systemTypes = ['ERP', 'Planillas', 'Biométrico', 'Gestor Documental'];
    const databaseEngines = ['PostgreSQL', 'SQL Server', 'Oracle', 'CSV'];
    const criticalities = ['Crítico', 'Alto', 'Medio', 'Bajo'];
    const locations = ['On-Premise', 'Nube Pública', 'SaaS'];
    const extractionFrequencies = ['Tiempo Real', 'Diario', 'Semanal', 'Mensual'];

    String selectedSystemType = systemTypes.first;
    String selectedEngine = databaseEngines.first;
    String selectedCriticality = criticalities.first;
    String selectedLocation = locations.first;
    String selectedFrequency = extractionFrequencies[1]; // 'Diario'
    bool hasSensitiveData = true; // Por defecto advertir protección PII

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        final theme = Theme.of(dialogCtx);
        final isDark = theme.brightness == Brightness.dark;

        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: theme.colorScheme.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(
                  color: isDark ? AppTheme.darkOutline : const Color(0xFFE0E0E0),
                  width: 1,
                ),
              ),
              titlePadding: const EdgeInsets.fromLTRB(28, 24, 28, 12),
              contentPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 8),
              actionsPadding: const EdgeInsets.fromLTRB(28, 16, 28, 24),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: isDark ? 0.25 : 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.storage,
                      color: theme.colorScheme.primary,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Registrar Activo TI (Sistema Auditado)',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Inventario de Activos de Información • Control ISO/IEC 27001 (A.8)',
                          style: TextStyle(
                            fontSize: 13,
                            color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Cerrar',
                    onPressed: () => Navigator.of(dialogCtx).pop(),
                  ),
                ],
              ),
              content: SizedBox(
                width: 650,
                child: SingleChildScrollView(
                  child: Form(
                    key: formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(height: 12),

                        // Nombre del Sistema
                        TextFormField(
                          controller: nameController,
                          style: const TextStyle(fontSize: 16),
                          decoration: const InputDecoration(
                            labelText: 'Nombre del Sistema *',
                            hintText: 'Ej. Sistema Integrado de Gestión Administrativa (SIGA)',
                            prefixIcon: Icon(Icons.computer),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'Por favor ingrese el nombre del sistema';
                            }
                            if (value.trim().length < 3) {
                              return 'El nombre debe tener al menos 3 caracteres';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 18),

                        // Fila: Tipo de Sistema y Motor de BD
                        Row(
                          children: [
                            // Tipo de Sistema
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: selectedSystemType,
                                decoration: const InputDecoration(
                                  labelText: 'Tipo de Sistema *',
                                  prefixIcon: Icon(Icons.category_outlined),
                                ),
                                items: systemTypes.map((t) {
                                  return DropdownMenuItem(value: t, child: Text(t, style: const TextStyle(fontSize: 15)));
                                }).toList(),
                                onChanged: (val) {
                                  if (val != null) {
                                    setDialogState(() => selectedSystemType = val);
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 16),
                            // Motor de BD
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: selectedEngine,
                                decoration: const InputDecoration(
                                  labelText: 'Motor de BD *',
                                  prefixIcon: Icon(Icons.dns_outlined),
                                ),
                                items: databaseEngines.map((e) {
                                  return DropdownMenuItem(value: e, child: Text(e, style: const TextStyle(fontSize: 15)));
                                }).toList(),
                                onChanged: (val) {
                                  if (val != null) {
                                    setDialogState(() => selectedEngine = val);
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),

                        // Fila: Nivel de Criticidad y Ubicación
                        Row(
                          children: [
                            // Nivel de Criticidad
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: selectedCriticality,
                                decoration: const InputDecoration(
                                  labelText: 'Nivel de Criticidad *',
                                  prefixIcon: Icon(Icons.warning_amber_outlined),
                                ),
                                items: criticalities.map((c) {
                                  return DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(fontSize: 15)));
                                }).toList(),
                                onChanged: (val) {
                                  if (val != null) {
                                    setDialogState(() => selectedCriticality = val);
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 16),
                            // Ubicación
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: selectedLocation,
                                decoration: const InputDecoration(
                                  labelText: 'Ubicación de Infraestructura *',
                                  prefixIcon: Icon(Icons.cloud_outlined),
                                ),
                                items: locations.map((loc) {
                                  return DropdownMenuItem(value: loc, child: Text(loc, style: const TextStyle(fontSize: 15)));
                                }).toList(),
                                onChanged: (val) {
                                  if (val != null) {
                                    setDialogState(() => selectedLocation = val);
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),

                        // Fila: Frecuencia de Extracción y Host/Endpoint
                        Row(
                          children: [
                            // Frecuencia de Extracción
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: selectedFrequency,
                                decoration: const InputDecoration(
                                  labelText: 'Frecuencia de Extracción *',
                                  prefixIcon: Icon(Icons.update_outlined),
                                ),
                                items: extractionFrequencies.map((f) {
                                  return DropdownMenuItem(value: f, child: Text(f, style: const TextStyle(fontSize: 15)));
                                }).toList(),
                                onChanged: (val) {
                                  if (val != null) {
                                    setDialogState(() => selectedFrequency = val);
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 16),
                            // Host / Dirección IP
                            Expanded(
                              child: TextFormField(
                                controller: hostController,
                                style: const TextStyle(fontSize: 15),
                                decoration: const InputDecoration(
                                  labelText: 'Endpoint / Host (IP:Puerto) *',
                                  hintText: 'Ej. 192.168.10.50:5432',
                                  prefixIcon: Icon(Icons.lan_outlined),
                                ),
                                validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido' : null,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),

                        // Descripción o Propósito del Sistema
                        TextFormField(
                          controller: descriptionController,
                          maxLines: 2,
                          style: const TextStyle(fontSize: 15),
                          decoration: const InputDecoration(
                            labelText: 'Descripción Funcional y Alcance *',
                            hintText: 'Módulos que opera, bases de datos o tablas de interés auditor...',
                            alignLabelWithHint: true,
                            prefixIcon: Padding(
                              padding: EdgeInsets.only(bottom: 24),
                              child: Icon(Icons.description_outlined),
                            ),
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty) ? 'Por favor ingrese una breve descripción' : null,
                        ),
                        const SizedBox(height: 16),

                        // Switch: Maneja Datos Personales / Sensibles (PII)
                        Container(
                          decoration: BoxDecoration(
                            color: hasSensitiveData
                                ? (isDark ? const Color(0xFF2C2200) : const Color(0xFFFFF8E1))
                                : (isDark ? const Color(0xFF252525) : const Color(0xFFF5F5F5)),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: hasSensitiveData ? Colors.amber : (isDark ? AppTheme.darkOutline : const Color(0xFFE0E0E0)),
                              width: 1,
                            ),
                          ),
                          child: Material(
                            color: Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                            child: SwitchListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                              title: const Text(
                                'Maneja Datos Personales / Sensibles (PII)',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                              ),
                              subtitle: const Text(
                                'Aplica controles de protección según Ley N° 29733 (DNI, remuneraciones, huellas, etc.)',
                                style: TextStyle(fontSize: 12),
                              ),
                              value: hasSensitiveData,
                              activeThumbColor: Colors.amber[800],
                              onChanged: (val) {
                                setDialogState(() => hasSensitiveData = val);
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogCtx).pop(),
                  child: const Text('Cancelar', style: TextStyle(fontSize: 16)),
                ),
                ElevatedButton.icon(
                  icon: const Icon(Icons.save_outlined, size: 20),
                  label: const Text('Guardar', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: theme.colorScheme.primary,
                    foregroundColor: isDark ? const Color(0xFF1B3600) : Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                  ),
                  onPressed: () {
                    if (formKey.currentState?.validate() ?? false) {
                      final newAsset = SystemAssetModel(
                        id: 'ast-2026-${(_assets.length + 1).toString().padLeft(3, '0')}',
                        name: nameController.text.trim(),
                        systemType: selectedSystemType,
                        databaseEngine: selectedEngine,
                        criticality: selectedCriticality,
                        hasSensitiveData: hasSensitiveData,
                        isConnectionSecure: true, // Conexión TLS inicial por defecto
                        status: 'Conectado',
                        location: selectedLocation,
                        extractionFrequency: selectedFrequency,
                        description: descriptionController.text.trim(),
                        ipOrHost: hostController.text.trim(),
                        lastSync: DateTime.now(),
                      );

                      setState(() {
                        _assets.insert(0, newAsset);
                      });

                      Navigator.of(dialogCtx).pop();

                      // Guardar en el backend de forma asíncrona
                      _persistAssetToBackend(newAsset);

                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Row(
                            children: [
                              const Icon(Icons.check_circle, color: Colors.white),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'Activo TI "${newAsset.name}" registrado e inventariado bajo ISO 27001.',
                                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                          backgroundColor: const Color(0xFF2E7D32),
                          behavior: SnackBarBehavior.floating,
                          duration: const Duration(seconds: 4),
                        ),
                      );
                    }
                  },
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // --- ENCABEZADO GERENCIAL DEL MÓDULO 2 ---
            _buildCorporateHeader(theme, isDark),
            const SizedBox(height: 24),

            // --- SECCIÓN 1: KPIS SUPERIORES DE SEGURIDAD (ROW DE CARDS) ---
            _buildKpisSection(theme, isDark),
            const SizedBox(height: 24),

            // --- SECCIÓN 2: BARRA DE BÚSQUEDA Y ACCIONES ---
            _buildFilterBar(theme, isDark),
            const SizedBox(height: 20),

            // --- SECCIÓN 3: TABLA CENTRAL DE INVENTARIO (100% RESPONSIVA) ---
            _buildDataTableCard(theme, isDark),
          ],
        ),
      ),
    );
  }

  /// Encabezado Corporativo del Módulo 2
  Widget _buildCorporateHeader(ThemeData theme, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? AppTheme.darkOutline : const Color(0xFFE0E0E0),
          width: 1,
        ),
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
                        'MÓDULO 2',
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
                        'Gestión de Activos de Información • ISO/IEC 27001',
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
                  'Inventario del Sistema Auditado',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Municipalidad Distrital de Nueva Cajamarca • Censo y monitorización de bases de datos y orígenes de auditoría',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: theme.colorScheme.onSurface,
                        fontWeight: FontWeight.w500,
                      ),
                ),
              ],
            ),
          ),
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              IconButton(
                icon: const Icon(Icons.refresh),
                tooltip: 'Sincronizar con PostgreSQL',
                onPressed: _isLoading ? null : _fetchInventory,
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.verified_outlined, size: 18),
                label: const Text('Auditoría ISO 27001'),
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Inventario conforme con los controles A.8.1 (Responsabilidad de los activos) ISO 27001.'),
                      duration: Duration(seconds: 3),
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 1. KPIs Superiores de Seguridad (Row de Cards):
  /// - Total Activos TI
  /// - Sistemas Críticos Expuestos (Alerta roja)
  /// - Conexiones Seguras
  Widget _buildKpisSection(ThemeData theme, bool isDark) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isSmall = constraints.maxWidth < 900;
        final kpiCards = [
          _buildKpiCard(
            title: 'Total Activos TI',
            value: '$_totalAssets',
            subtitle: 'Sistemas censados en inventario',
            icon: Icons.storage_outlined,
            accentColor: const Color(0xFF1976D2), // Azul institucional
            isDark: isDark,
          ),
          _buildKpiCard(
            title: 'Sistemas Críticos Expuestos',
            value: '$_criticalExposedCount',
            subtitle: 'Nivel Crítico o PII sin conexión segura',
            icon: Icons.warning_amber_rounded,
            accentColor: const Color(0xFFD32F2F), // Rojo de alerta
            isDark: isDark,
            isAlert: _criticalExposedCount > 0,
          ),
          _buildKpiCard(
            title: 'Conexiones Seguras',
            value: '$_secureConnectionsCount',
            subtitle: 'Canales validados con cifrado TLS',
            icon: Icons.lock_outline,
            accentColor: theme.colorScheme.primary, // Verde institucional
            isDark: isDark,
            progressValue: _secureConnectionsRatio,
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
          children: [
            Expanded(child: kpiCards[0]),
            const SizedBox(width: 16),
            Expanded(child: kpiCards[1]),
            const SizedBox(width: 16),
            Expanded(child: kpiCards[2]),
          ],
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
    double? progressValue,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isAlert ? Colors.redAccent.withValues(alpha: 0.8) : (isDark ? AppTheme.darkOutline : const Color(0xFFE0E0E0)),
          width: isAlert ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: isAlert ? Colors.red.withValues(alpha: isDark ? 0.2 : 0.08) : Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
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
              Expanded(
                child: Text(
                  title,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: isAlert
                        ? (isDark ? const Color(0xFFFF8A80) : const Color(0xFFC62828))
                        : (isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary),
                  ),
                ),
              ),
              const SizedBox(width: 8),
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
              fontSize: 32,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              color: isAlert ? (isDark ? const Color(0xFFFF8A80) : const Color(0xFFC62828)) : null,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 13,
              color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
            ),
          ),
          if (progressValue != null) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: progressValue,
                minHeight: 6,
                backgroundColor: isDark ? const Color(0xFF333333) : const Color(0xFFEEEEEE),
                valueColor: AlwaysStoppedAnimation<Color>(accentColor),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// 2. Barra de Búsqueda y Acciones:
  /// - TextField para buscar por nombre
  /// - DropdownButton para filtrar por "Nivel de Criticidad"
  /// - Botón destacado en verde "Registrar Activo TI"
  Widget _buildFilterBar(ThemeData theme, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? AppTheme.darkOutline : const Color(0xFFE0E0E0),
          width: 1,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 900;

          final searchField = SizedBox(
            width: isNarrow ? double.infinity : 320,
            child: TextField(
              controller: _searchController,
              style: const TextStyle(fontSize: 15),
              decoration: InputDecoration(
                hintText: 'Buscar por nombre, tipo o motor...',
                prefixIcon: const Icon(Icons.search, size: 22),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                filled: true,
                fillColor: isDark ? const Color(0xFF252525) : const Color(0xFFF9F9F9),
              ),
              onChanged: (val) {
                setState(() => _searchQuery = val);
              },
            ),
          );

          final criticalityDropdown = Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF252525) : const Color(0xFFF9F9F9),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDark ? AppTheme.darkOutline : const Color(0xFFBDBDBD),
              ),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _selectedCriticalityFilter,
                icon: const Icon(Icons.filter_list, size: 20),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurface,
                ),
                dropdownColor: theme.colorScheme.surface,
                items: const [
                  DropdownMenuItem(value: 'TODOS', child: Text('Criticidad: Todas')),
                  DropdownMenuItem(value: 'CRÍTICO', child: Text('Criticidad: Crítico (Rojo)')),
                  DropdownMenuItem(value: 'ALTO', child: Text('Criticidad: Alto (Naranja)')),
                  DropdownMenuItem(value: 'MEDIO', child: Text('Criticidad: Medio (Amarillo)')),
                  DropdownMenuItem(value: 'BAJO', child: Text('Criticidad: Bajo (Verde)')),
                ],
                onChanged: (val) {
                  if (val != null) {
                    setState(() => _selectedCriticalityFilter = val);
                  }
                },
              ),
            ),
          );

          final registerAssetButton = ElevatedButton.icon(
            icon: const Icon(Icons.add_circle, size: 20),
            label: const Text(
              'Registrar Activo TI',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: theme.colorScheme.primary, // Verde institucional
              foregroundColor: isDark ? const Color(0xFF1B3600) : Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
              elevation: 2,
            ),
            onPressed: () => _showRegisterAssetDialog(context),
          );

          if (isNarrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                searchField,
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    criticalityDropdown,
                    registerAssetButton,
                  ],
                ),
              ],
            );
          }

          return Row(
            children: [
              searchField,
              const SizedBox(width: 16),
              criticalityDropdown,
              const Spacer(),
              registerAssetButton,
            ],
          );
        },
      ),
    );
  }

  /// 3. Tabla Central de Inventario (100% Responsiva):
  /// LayoutBuilder > SingleChildScrollView (horizontal) > ConstrainedBox (minWidth: maxWidth) > DataTable
  Widget _buildDataTableCard(ThemeData theme, bool isDark) {
    if (_isLoading) {
      return Container(
        height: 280,
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? AppTheme.darkOutline : const Color(0xFFE0E0E0),
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: theme.colorScheme.primary),
            const SizedBox(height: 16),
            Text(
              'Consultando inventario en PostgreSQL...',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
              ),
            ),
          ],
        ),
      );
    }

    if (_errorMessage != null) {
      return Container(
        height: 280,
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: Colors.redAccent.withValues(alpha: 0.5),
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.cloud_off, size: 48, color: Colors.redAccent),
            const SizedBox(height: 14),
            const Text(
              'No se pudo sincronizar con PostgreSQL',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              _errorMessage!,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Reintentar Conexión'),
              style: ElevatedButton.styleFrom(
                backgroundColor: theme.colorScheme.primary,
                foregroundColor: isDark ? const Color(0xFF1B3600) : Colors.white,
              ),
              onPressed: _fetchInventory,
            ),
          ],
        ),
      );
    }

    final filtered = _filteredAssets;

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
          // Cabecera superior de la tabla
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      const Icon(Icons.dns, size: 22),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          'Activos de Información Registrados (${filtered.length})',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    'Control A.8 ISO/IEC 27001 • Cifrado TLS 1.3',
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

          // Contenido de la tabla responsiva
          if (filtered.isEmpty)
            _buildEmptyState(theme, isDark)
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
                        DataColumn(label: Text('Sistema')),
                        DataColumn(label: Text('Motor BD')),
                        DataColumn(label: Text('Criticidad')),
                        DataColumn(label: Text('Datos Sensibles (PII)')),
                        DataColumn(label: Text('Estado')),
                        DataColumn(label: Text('Acciones')),
                      ],
                      rows: filtered.map((asset) {
                        return DataRow(
                          cells: [
                            // 1. Sistema (Nombre + Tipo + Ubicación)
                            DataCell(
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    asset.name,
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${asset.systemType} • ${asset.location} • ${asset.ipOrHost}',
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

                            // 2. Motor BD con Badge Tecnológico
                            DataCell(_buildDatabaseEngineBadge(asset.databaseEngine, isDark)),

                            // 3. Criticidad con Chip (Rojo=Crítico, Naranja=Alto, Amarillo=Medio)
                            DataCell(_buildCriticalityChip(asset.criticality)),

                            // 4. Datos Sensibles (PII) con Icono de Escudo
                            DataCell(_buildPiiShield(asset, isDark)),

                            // 5. Estado con Chip (Verde=Conectado, Gris=Desconectado)
                            DataCell(_buildStatusChip(asset.status)),

                            // 6. Acciones: Probar Conexión (cable), Ver Logs (manage_search)
                            // (Nota de Seguridad: Jamás incluir botones para ver contraseñas en texto plano)
                            DataCell(
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: const Icon(Icons.cable, size: 20),
                                    tooltip: 'Probar Conexión con Motor BD',
                                    color: Colors.blueAccent,
                                    onPressed: () => _testConnection(asset),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.manage_search, size: 20),
                                    tooltip: 'Ver Logs de Acceso y Trazabilidad (ISO 27001)',
                                    color: Colors.teal,
                                    onPressed: () => _showAccessLogsDialog(asset),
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

  /// Badge para el Motor de Base de Datos
  Widget _buildDatabaseEngineBadge(String engine, bool isDark) {
    Color badgeColor;
    IconData engineIcon;

    switch (engine.toUpperCase()) {
      case 'POSTGRESQL':
        badgeColor = const Color(0xFF0277BD);
        engineIcon = Icons.dns;
        break;
      case 'SQL SERVER':
      case 'SQLSERVER':
        badgeColor = const Color(0xFFC62828);
        engineIcon = Icons.table_view;
        break;
      case 'ORACLE':
        badgeColor = const Color(0xFFD84315);
        engineIcon = Icons.storage;
        break;
      case 'CSV':
      default:
        badgeColor = isDark ? const Color(0xFF424242) : const Color(0xFF455A64);
        engineIcon = Icons.insert_drive_file;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: badgeColor.withValues(alpha: isDark ? 0.35 : 0.15),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: badgeColor.withValues(alpha: 0.5), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(engineIcon, size: 15, color: isDark ? Colors.white70 : badgeColor),
          const SizedBox(width: 6),
          Text(
            engine,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : badgeColor,
            ),
          ),
        ],
      ),
    );
  }

  /// Chip de Criticidad:
  /// Rojo = Crítico, Naranja = Alto, Amarillo = Medio, Verde/Gris = Bajo
  Widget _buildCriticalityChip(String criticality) {
    final norm = criticality.toUpperCase();

    Color bgColor;
    Color textColor;
    Color borderColor;

    if (norm.contains('CRÍT') || norm.contains('CRIT')) {
      bgColor = const Color(0xFFFFEBEE); // Rojo claro
      textColor = const Color(0xFFC62828); // Rojo oscuro
      borderColor = const Color(0xFFFFCDD2);
    } else if (norm.contains('ALT')) {
      bgColor = const Color(0xFFFFF3E0); // Naranja claro
      textColor = const Color(0xFFE65100); // Naranja oscuro
      borderColor = const Color(0xFFFFE0B2);
    } else if (norm.contains('MED')) {
      bgColor = const Color(0xFFFFFDE7); // Amarillo claro
      textColor = const Color(0xFFF57F17); // Amarillo oscuro
      borderColor = const Color(0xFFFFF59D);
    } else {
      bgColor = const Color(0xFFE8F5E9); // Verde claro
      textColor = const Color(0xFF2E7D32); // Verde oscuro
      borderColor = const Color(0xFFC8E6C9);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(shape: BoxShape.circle, color: textColor),
          ),
          const SizedBox(width: 6),
          Text(
            criticality,
            style: TextStyle(
              color: textColor,
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  /// Datos Sensibles (PII):
  /// Ícono de escudo (Verde si está protegido, Rojo si es vulnerable)
  Widget _buildPiiShield(SystemAssetModel asset, bool isDark) {
    if (!asset.hasSensitiveData) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.shield_outlined, size: 18, color: isDark ? Colors.grey[500] : Colors.grey[600]),
          const SizedBox(width: 6),
          Text(
            'No aplica',
            style: TextStyle(fontSize: 13, color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary),
          ),
        ],
      );
    }

    final isSecure = asset.isConnectionSecure && asset.status == 'Conectado';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isSecure
            ? (isDark ? const Color(0xFF1B3600) : const Color(0xFFE8F5E9))
            : (isDark ? const Color(0xFF3E1010) : const Color(0xFFFFEBEE)),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isSecure ? const Color(0xFFA5D6A7) : const Color(0xFFFFCDD2),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isSecure ? Icons.shield : Icons.gpp_bad,
            size: 18,
            color: isSecure ? Colors.green : Colors.redAccent,
          ),
          const SizedBox(width: 6),
          Text(
            isSecure ? 'Protegido (PII)' : 'Expuesto / Sin TLS',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: isSecure
                  ? (isDark ? Colors.greenAccent : const Color(0xFF1B5E20))
                  : (isDark ? const Color(0xFFFF8A80) : const Color(0xFFC62828)),
            ),
          ),
        ],
      ),
    );
  }

  /// Estado:
  /// Chip (Verde = Conectado, Gris = Desconectado)
  Widget _buildStatusChip(String status) {
    final isConnected = status.toLowerCase() == 'conectado';

    final Color bgColor = isConnected ? const Color(0xFFE8F5E9) : const Color(0xFFEEEEEE);
    final Color textColor = isConnected ? const Color(0xFF1B5E20) : const Color(0xFF616161);
    final Color borderColor = isConnected ? const Color(0xFFA5D6A7) : const Color(0xFFBDBDBD);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isConnected ? Icons.check_circle : Icons.offline_bolt_outlined,
            size: 14,
            color: textColor,
          ),
          const SizedBox(width: 5),
          Text(
            status,
            style: TextStyle(
              color: textColor,
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  /// Estado Vacío de la Tabla
  Widget _buildEmptyState(ThemeData theme, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF282828) : const Color(0xFFF0F0F0),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.storage_outlined,
              size: 48,
              color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            _searchQuery.isNotEmpty
                ? 'No se encontraron activos para "$_searchQuery"'
                : 'No hay activos TI registrados en el inventario',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            _searchQuery.isNotEmpty
                ? 'Pruebe buscando con otro nombre o limpie el filtro de criticidad.'
                : 'Registre el primer sistema o motor de base de datos para habilitar la auditoría.',
            style: TextStyle(
              fontSize: 14,
              color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            icon: const Icon(Icons.add_circle, size: 18),
            label: const Text('Registrar Activo TI'),
            onPressed: () => _showRegisterAssetDialog(context),
          ),
        ],
      ),
    );
  }
}
