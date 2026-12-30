import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/attendance_provider.dart';
import '../../models/hr_models.dart';
import '../glass_container.dart';
import '../glass_dialog.dart';
import '../neu_button.dart';

class HrLocationsTab extends StatefulWidget {
  final String searchQuery;
  final Function(WorkLocation location)? onEdit;
  final Function(String id)? onDelete;

  const HrLocationsTab({
    super.key,
    required this.searchQuery,
    this.onEdit,
    this.onDelete,
  });

  @override
  State<HrLocationsTab> createState() => _HrLocationsTabState();
}

class _HrLocationsTabState extends State<HrLocationsTab> {
  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<AttendanceProvider>(context);
    final locations = provider.locations;

    if (locations.isEmpty) {
      return _buildEmptyState(context);
    }

    final filtered = widget.searchQuery.isEmpty
        ? locations
        : locations
            .where((l) => l.name.toLowerCase().contains(widget.searchQuery.toLowerCase()))
            .toList();

    if (filtered.isEmpty) {
      return _buildEmptyState(context);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = constraints.maxWidth > 1400
            ? 4
            : constraints.maxWidth > 950
                ? 3
                : constraints.maxWidth > 650
                    ? 2
                    : 1;

        if (crossAxisCount == 1) {
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            itemCount: filtered.length,
            separatorBuilder: (_, __) => const SizedBox(height: 14),
            itemBuilder: (context, index) {
              return _buildLocationCard(context, filtered[index], provider);
            },
          );
        }

        final hasAnyWifi = filtered.any(
          (l) =>
              (l.wifiSsid != null && l.wifiSsid!.isNotEmpty) ||
              (l.wifiBssid != null && l.wifiBssid!.isNotEmpty),
        );

        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            mainAxisExtent: hasAnyWifi ? 166 : 132,
            crossAxisSpacing: 16,
            mainAxisSpacing: 16,
          ),
          itemCount: filtered.length,
          itemBuilder: (context, index) {
            return _buildLocationCard(context, filtered[index], provider);
          },
        );
      },
    );
  }

  Widget _buildLocationCard(BuildContext context, WorkLocation location, AttendanceProvider provider) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subtextColor = isDark ? Colors.white60 : const Color(0xFF64748B);

    return GlassContainer(
      borderRadius: 16,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: const Color(0xFF8B5CF6).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xFF8B5CF6).withValues(alpha: 0.25),
                  ),
                ),
                child: const Icon(
                  Icons.location_on_outlined,
                  color: Color(0xFF8B5CF6),
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      location.name,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: textColor,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${provider.translate('radius_label')}: ${location.radius.toInt()}m',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: subtextColor,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Tooltip(
                    message: provider.translate('edit_location'),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () {
                        if (widget.onEdit != null) {
                          widget.onEdit!(location);
                        } else {
                          showLocationDialog(context, location: location);
                        }
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(5),
                        child: Icon(
                          Icons.edit_outlined,
                          size: 18,
                          color: isDark ? Colors.white70 : Colors.black54,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Tooltip(
                    message: '${provider.translate('delete')} ${provider.translate('locations')}',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () => _showDeleteConfirm(context, location, provider),
                      child: const Padding(
                        padding: EdgeInsets.all(5),
                        child: Icon(
                          Icons.delete_outline,
                          size: 18,
                          color: Color(0xFFEF4444),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),

          Divider(
            height: 16,
            thickness: 1,
            color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.06),
          ),

          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white.withValues(alpha: 0.03) : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.05),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.radar_rounded, size: 14, color: Color(0xFF10B981)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${location.radius.toInt()}m ${provider.translate('geofence_suffix')}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: isDark ? Colors.white70 : const Color(0xFF475569),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white.withValues(alpha: 0.03) : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.05),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.gps_fixed_rounded, size: 14, color: Color(0xFF8B5CF6)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${location.latitude.toStringAsFixed(4)}, ${location.longitude.toStringAsFixed(4)}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: isDark ? Colors.white70 : const Color(0xFF475569),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if ((location.wifiSsid != null && location.wifiSsid!.isNotEmpty) ||
              (location.wifiBssid != null && location.wifiBssid!.isNotEmpty)) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: location.requireWifi
                    ? const Color(0xFF00CBB4).withValues(alpha: 0.1)
                    : (isDark ? Colors.white.withValues(alpha: 0.03) : const Color(0xFFF8FAFC)),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: location.requireWifi
                      ? const Color(0xFF00CBB4).withValues(alpha: 0.3)
                      : (isDark ? Colors.white : Colors.black).withValues(alpha: 0.05),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.wifi_rounded,
                    size: 14,
                    color: location.requireWifi ? const Color(0xFF00CBB4) : const Color(0xFF64748B),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${location.wifiSsid?.isNotEmpty == true ? location.wifiSsid : 'Wi-Fi'}${location.wifiBssid?.isNotEmpty == true ? ' (${location.wifiBssid})' : ''}${location.requireWifi ? ' • ${provider.translate('require_wifi')}' : ''}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: location.requireWifi
                            ? const Color(0xFF00CBB4)
                            : (isDark ? Colors.white70 : const Color(0xFF475569)),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.location_on_outlined,
            size: 64,
            color: isDark ? Colors.white24 : Colors.grey.shade300,
          ),
          const SizedBox(height: 16),
          Text(
            'No Work Locations Found',
            style: TextStyle(
              fontSize: 16,
              color: isDark ? Colors.white60 : Colors.grey.shade600,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  void _showDeleteConfirm(
    BuildContext context,
    WorkLocation location,
    AttendanceProvider provider,
  ) {
    final now = DateTime.now();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final locCompany = location.companyCode.trim().toLowerCase();

    // 1. Check active policy groups explicitly assigned to this location
    final assignedGroups = provider.groups
        .where((g) => location.groupIds.contains(g.id))
        .toList();
    final assignedGroupIds = assignedGroups.map((g) => g.id).toSet();

    // Active (non-disabled, non-resigned) employees in this location's company
    final companyActiveEmployees = provider.employees.where((emp) {
      if (emp.disabled || emp.isResignedAsOf(now)) return false;
      final empComp = emp.companyCode.trim().toLowerCase();
      return empComp == locCompany ||
          (empComp.isEmpty && (locCompany.isEmpty || locCompany == 'amada'));
    }).toList();

    final groupAffectedEmployees = assignedGroupIds.isEmpty
        ? <CompanyEmployee>[]
        : companyActiveEmployees.where((emp) {
            final currentGroupId =
                provider.getGroupIdForDate(emp, now) ?? emp.groupId;
            return currentGroupId != null &&
                assignedGroupIds.contains(currentGroupId);
          }).toList();

    // 2. Check if deleting this location would leave any active employee who currently
    //    clocks in here with ZERO allowed clock-in zones
    final companyLocs = provider.locations.where((l) {
      final c = l.companyCode.trim().toLowerCase();
      return c == locCompany ||
          (locCompany.isEmpty && (c.isEmpty || c == 'amada'));
    }).toList();
    final remainingLocs = companyLocs.where((l) => l.id != location.id).toList();
    final remainingHasGroups = remainingLocs.any((l) => l.groupIds.isNotEmpty);

    bool hasRemainingZone(CompanyEmployee emp) {
      if (emp.structureId != null) {
        final struct = provider.structures
            .where((s) => s.id == emp.structureId)
            .firstOrNull;
        if (struct != null &&
            struct.latitude != null &&
            struct.longitude != null &&
            struct.radius != null) {
          return true;
        }
      }
      final gId = provider.getGroupIdForDate(emp, now) ?? emp.groupId;
      for (final loc in remainingLocs) {
        if (gId != null && gId.isNotEmpty) {
          if (loc.groupIds.contains(gId) ||
              (!remainingHasGroups && loc.groupIds.isEmpty)) {
            return true;
          }
        } else {
          if (!remainingHasGroups || loc.groupIds.isEmpty) {
            return true;
          }
        }
      }
      return false;
    }

    final employeesLosingLastZone = <CompanyEmployee>[];
    for (final emp in companyActiveEmployees) {
      final currentZones = provider.getAllowedZones(emp);
      final usesThisLocation = currentZones.any((z) => z['id'] == location.id);
      if (usesThisLocation && !hasRemainingZone(emp)) {
        employeesLosingLastZone.add(emp);
      }
    }

    // 3. Informational check: structures that copied this location name as a preset
    //    (coordinates are copied directly onto OrgStructure so deleting is safe)
    final normLocName = location.name.trim().toLowerCase();
    final copiedPresetStructures = normLocName.isEmpty
        ? <OrgStructure>[]
        : provider.structures
            .where((s) => s.location.trim().toLowerCase() == normLocName)
            .toList();

    final isBlocked =
        assignedGroups.isNotEmpty || employeesLosingLastZone.isNotEmpty;

    if (isBlocked) {
      final affectedCount = assignedGroups.isNotEmpty
          ? groupAffectedEmployees.length
          : employeesLosingLastZone.length;
      showGlassDialog(
        context: context,
        title: provider.translate('loc_delete_title'),
        subtitle: provider.translate('loc_delete_blocked_subtitle'),
        icon: Icons.warning_amber_rounded,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withValues(alpha: isDark ? 0.14 : 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFFEF4444).withValues(alpha: 0.3),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    assignedGroups.isNotEmpty
                        ? provider.translate('loc_delete_blocked_groups_msg')
                        : provider
                            .translate('loc_delete_blocked_last_zone_msg')
                            .replaceAll('{count}', '${employeesLosingLastZone.length}'),
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.45,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                  if (assignedGroups.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: assignedGroups.map((g) {
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(50),
                            border: Border.all(
                              color: const Color(0xFFEF4444).withValues(alpha: 0.3),
                            ),
                          ),
                          child: Text(
                            g.name,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFEF4444),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                  if (affectedCount > 0) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Icon(
                          Icons.people_outline_rounded,
                          size: 16,
                          color: Color(0xFFEF4444),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            provider
                                .translate('loc_affected_employees')
                                .replaceAll('{count}', '$affectedCount'),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFEF4444),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        actions: [
          NeuButton(
            label: provider.translate('close'),
            variant: NeuButtonVariant.whitePill,
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      );
      return;
    }

    showGlassDialog(
      context: context,
      title: provider.translate('loc_delete_title'),
      subtitle: provider.translate('delete_confirm_title'),
      icon: Icons.delete_outline,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            provider
                .translate('loc_delete_confirm_msg')
                .replaceAll('{name}', location.name),
            style: TextStyle(
              fontSize: 13.5,
              height: 1.45,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
          if (copiedPresetStructures.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF0284C7).withValues(alpha: isDark ? 0.14 : 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: const Color(0xFF0284C7).withValues(alpha: 0.25),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 17,
                    color: Color(0xFF0284C7),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      provider
                          .translate('loc_structure_preset_note')
                          .replaceAll('{count}', '${copiedPresetStructures.length}'),
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: isDark ? Colors.white70 : const Color(0xFF334155),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(provider.translate('cancel')),
        ),
        NeuButton(
          label: provider.translate('delete'),
          variant: NeuButtonVariant.danger,
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          onPressed: () {
            Navigator.pop(context);
            if (widget.onDelete != null) {
              widget.onDelete!(location.id);
            } else {
              provider.deleteLocation(location.id);
            }
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  provider
                      .translate('loc_deleted_success')
                      .replaceAll('{name}', location.name),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

void showLocationDialog(BuildContext context, {WorkLocation? location}) {
  final nameController = TextEditingController(text: location?.name ?? '');
  final latController = TextEditingController(text: (location?.latitude ?? 0.0).toString());
  final lngController = TextEditingController(text: (location?.longitude ?? 0.0).toString());
  final radiusController = TextEditingController(text: (location?.radius ?? 100.0).toString());
  final bssidController = TextEditingController(text: location?.wifiBssid ?? '');
  final ssidController = TextEditingController(text: location?.wifiSsid ?? '');
  bool requireWifiVal = location?.requireWifi ?? false;
  bool isDetectingWifi = false;
  final provider = Provider.of<AttendanceProvider>(context, listen: false);

  showGlassDialog(
    context: context,
    title: location == null ? provider.translate('add_new_location') : provider.translate('edit_location'),
    subtitle: provider.translate('fill_details_below'),
    icon: Icons.location_on_outlined,
    content: StatefulBuilder(
      builder: (context, setDialogState) {
        return SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: nameController,
                decoration: InputDecoration(
                  labelText: provider.translate('location_name_label'),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: latController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: provider.translate('latitude_label'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: lngController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: provider.translate('longitude_label'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: radiusController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: '${provider.translate('radius')} (${provider.translate('meters')})',
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF00CBB4).withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xFF00CBB4).withValues(alpha: 0.2),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.wifi_rounded, size: 18, color: Color(0xFF00CBB4)),
                        const SizedBox(width: 8),
                        Text(
                          provider.translate('office_wifi_verification'),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF00CBB4),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      provider.translate('wifi_bssid_help'),
                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: ssidController,
                      decoration: InputDecoration(
                        labelText: provider.translate('wifi_ssid'),
                        hintText: 'e.g. Office_WiFi',
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: bssidController,
                      decoration: InputDecoration(
                        labelText: provider.translate('wifi_bssid'),
                        hintText: 'e.g. 00:11:22:33:44:55',
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        NeuButton(
                          label: provider.translate('detect_current_wifi'),
                          variant: NeuButtonVariant.primary,
                          isLoading: isDetectingWifi,
                          icon: const Icon(Icons.wifi_find_rounded, size: 15),
                          height: 32,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          onPressed: isDetectingWifi
                              ? null
                              : () async {
                                  setDialogState(() => isDetectingWifi = true);
                                  try {
                                    final wifi = await provider.getCurrentWifiDetails();
                                    setDialogState(() {
                                      isDetectingWifi = false;
                                      if (wifi['bssid'] != null) bssidController.text = wifi['bssid']!;
                                      if (wifi['ssid'] != null) ssidController.text = wifi['ssid']!;
                                    });
                                    if (context.mounted) {
                                      if (wifi['bssid'] != null || wifi['ssid'] != null) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              provider.translate('wifi_detected', params: {
                                                'ssid': wifi['ssid'] ?? 'Wi-Fi',
                                                'bssid': wifi['bssid'] ?? '',
                                              }),
                                            ),
                                            backgroundColor: const Color(0xFF00CBB4),
                                            duration: const Duration(seconds: 3),
                                          ),
                                        );
                                      } else {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text(wifi['error'] ?? provider.translate('no_wifi_detected')),
                                            backgroundColor: Colors.redAccent,
                                            duration: const Duration(seconds: 4),
                                          ),
                                        );
                                      }
                                    }
                                  } catch (e) {
                                    setDialogState(() => isDetectingWifi = false);
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text('Error: $e'),
                                          backgroundColor: Colors.redAccent,
                                        ),
                                      );
                                    }
                                  }
                                },
                        ),
                        const Spacer(),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Switch(
                              value: requireWifiVal,
                              activeThumbColor: const Color(0xFF00CBB4),
                              onChanged: (val) {
                                setDialogState(() {
                                  requireWifiVal = val;
                                });
                              },
                            ),
                            Text(
                              provider.translate('require_wifi'),
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(provider.translate('cancel')),
      ),
      NeuButton(
        label: provider.translate('save_changes'),
        variant: NeuButtonVariant.primary,
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        onPressed: () {
          final targetCompany = provider.currentCompanyCode == 'all' ? '' : provider.currentCompanyCode;
          final newLoc = WorkLocation(
            id: location?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
            name: nameController.text.trim(),
            latitude: double.tryParse(latController.text) ?? 0.0,
            longitude: double.tryParse(lngController.text) ?? 0.0,
            radius: double.tryParse(radiusController.text) ?? 100.0,
            companyCode: (location != null && location.companyCode.isNotEmpty)
                ? location.companyCode
                : targetCompany,
            wifiBssid: bssidController.text.trim().isNotEmpty ? bssidController.text.trim() : null,
            wifiSsid: ssidController.text.trim().isNotEmpty ? ssidController.text.trim() : null,
            requireWifi: requireWifiVal,
          );
          if (location == null) {
            provider.addLocation(newLoc);
          } else {
            provider.updateLocation(newLoc);
          }
          Navigator.pop(context);
        },
      ),
    ],
  );
}
