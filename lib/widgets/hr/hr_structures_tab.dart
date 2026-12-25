import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/attendance_provider.dart';
import '../../models/hr_models.dart';
import '../../screens/map_picker_screen.dart';
import '../glass_container.dart';
import '../glass_dialog.dart';
import '../neu_button.dart';

class HrStructuresTab extends StatefulWidget {
  final String searchQuery;
  final Function(OrgStructure structure)? onEdit;
  final Function(String id)? onDelete;

  const HrStructuresTab({
    super.key,
    required this.searchQuery,
    this.onEdit,
    this.onDelete,
  });

  @override
  State<HrStructuresTab> createState() => _HrStructuresTabState();
}

class _HrStructuresTabState extends State<HrStructuresTab> {
  bool _isChartView = true;
  final Set<String> _collapsedIds = {};
  final TransformationController _transformCtrl = TransformationController();
  double _zoom = 1.0;

  @override
  void dispose() {
    _transformCtrl.dispose();
    super.dispose();
  }

  void _setZoom(double next) {
    final clamped = next.clamp(0.4, 1.8);
    setState(() {
      _zoom = clamped;
      _transformCtrl.value = Matrix4.identity()
        ..scaleByDouble(clamped, clamped, clamped, 1.0);
    });
  }

  void _resetZoom() {
    setState(() {
      _zoom = 1.0;
      _transformCtrl.value = Matrix4.identity();
    });
  }

  static const List<Color> _levelColors = [
    Color(0xFF2563EB), // Level 0 (Root Dept)
    Color(0xFF10B981), // Level 1
    Color(0xFF6366F1), // Level 2
    Color(0xFFF59E0B), // Level 3
    Color(0xFF06B6D4), // Level 4+
  ];

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<AttendanceProvider>(context);
    final structures = provider.structures;

    if (structures.isEmpty) {
      return _buildEmptyState(context);
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF141E30) : Colors.white;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subColor = isDark ? Colors.white60 : const Color(0xFF64748B);

    final q = widget.searchQuery.trim().toLowerCase();
    final filtered = q.isEmpty
        ? structures
        : structures
            .where((s) => s.name.toLowerCase().contains(q))
            .toList();

    // Summary stats
    final validIds = structures.map((s) => s.id).toSet();
    final rootCount = structures
        .where((s) =>
            s.parentId == null ||
            s.parentId!.isEmpty ||
            !validIds.contains(s.parentId))
        .length;
    final subCount = structures.length - rootCount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Top Toolbar: View Switcher (Org Chart / Cards) + Stats + Zoom Controls
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
            ),
            child: Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                // Left: View Toggle + Summary Chips
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.06)
                            : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: borderColor),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildViewToggleBtn(
                            label: provider.translate('org_chart_view'),
                            icon: Icons.account_tree_rounded,
                            active: _isChartView,
                            isDark: isDark,
                            onTap: () => setState(() => _isChartView = true),
                          ),
                          _buildViewToggleBtn(
                            label: provider.translate('org_grid_view'),
                            icon: Icons.grid_view_rounded,
                            active: !_isChartView,
                            isDark: isDark,
                            onTap: () => setState(() => _isChartView = false),
                          ),
                        ],
                      ),
                    ),
                    _buildStatChip(
                      provider.translate('total_departments_label'),
                      '${structures.length}',
                      const Color(0xFF2563EB),
                      Icons.corporate_fare_rounded,
                      isDark,
                    ),
                    _buildStatChip(
                      provider.translate('root_department'),
                      '$rootCount',
                      const Color(0xFF10B981),
                      Icons.hub_outlined,
                      isDark,
                    ),
                    _buildStatChip(
                      provider.translate('sub_departments_label'),
                      '$subCount',
                      const Color(0xFF6366F1),
                      Icons.subdirectory_arrow_right_rounded,
                      isDark,
                    ),
                  ],
                ),

                // Right: Org Chart Controls (Expand / Collapse / Zoom)
                if (_isChartView)
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (_collapsedIds.isNotEmpty)
                        OutlinedButton.icon(
                          onPressed: () => setState(() => _collapsedIds.clear()),
                          icon: const Icon(Icons.unfold_more_rounded, size: 16),
                          label: Text(
                            provider.translate('expand_all'),
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: textColor,
                            side: BorderSide(color: borderColor),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            minimumSize: const Size(0, 34),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        )
                      else if (subCount > 0)
                        OutlinedButton.icon(
                          onPressed: () {
                            setState(() {
                              for (final s in structures) {
                                final hasChild = structures.any((c) => c.parentId == s.id);
                                if (hasChild) _collapsedIds.add(s.id);
                              }
                            });
                          },
                          icon: const Icon(Icons.unfold_less_rounded, size: 16),
                          label: Text(
                            provider.translate('collapse_all'),
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: textColor,
                            side: BorderSide(color: borderColor),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            minimumSize: const Size(0, 34),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        ),
                      Container(
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.05)
                              : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: borderColor),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: '-',
                              icon: const Icon(Icons.remove_rounded, size: 17),
                              onPressed: () => _setZoom(_zoom - 0.15),
                              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                              padding: EdgeInsets.zero,
                              color: textColor,
                            ),
                            Text(
                              '${(_zoom * 100).round()}%',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: subColor,
                              ),
                            ),
                            IconButton(
                              tooltip: '+',
                              icon: const Icon(Icons.add_rounded, size: 17),
                              onPressed: () => _setZoom(_zoom + 0.15),
                              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                              padding: EdgeInsets.zero,
                              color: textColor,
                            ),
                            Container(width: 1, height: 18, color: borderColor),
                            IconButton(
                              tooltip: provider.translate('reset_zoom'),
                              icon: const Icon(Icons.center_focus_strong_rounded, size: 17),
                              onPressed: _resetZoom,
                              constraints: const BoxConstraints(minWidth: 34, minHeight: 32),
                              padding: EdgeInsets.zero,
                              color: const Color(0xFF2563EB),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),

        // Main Content Area: Org Chart OR Grid View
        Expanded(
          child: filtered.isEmpty
              ? _buildEmptyState(context)
              : _isChartView
                  ? _buildOrgChartView(context, structures, q, provider, isDark)
                  : LayoutBuilder(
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
                              return _buildStructureCard(context, filtered[index], provider);
                            },
                          );
                        }

                        return GridView.builder(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: crossAxisCount,
                            mainAxisExtent: 166,
                            crossAxisSpacing: 16,
                            mainAxisSpacing: 16,
                          ),
                          itemCount: filtered.length,
                          itemBuilder: (context, index) {
                            return _buildStructureCard(context, filtered[index], provider);
                          },
                        );
                      },
                    ),
        ),
      ],
    );
  }

  Widget _buildViewToggleBtn({
    required String label,
    required IconData icon,
    required bool active,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(7),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF2563EB) : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: active
                  ? Colors.white
                  : (isDark ? Colors.white70 : const Color(0xFF475569)),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: active ? FontWeight.bold : FontWeight.w600,
                color: active
                    ? Colors.white
                    : (isDark ? Colors.white70 : const Color(0xFF475569)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatChip(
    String label,
    String val,
    Color color,
    IconData icon,
    bool isDark,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.16 : 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            '$label: ',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white70 : const Color(0xFF475569),
            ),
          ),
          Text(
            val,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOrgChartView(
    BuildContext context,
    List<OrgStructure> allStructures,
    String searchQuery,
    AttendanceProvider provider,
    bool isDark,
  ) {
    final validIds = allStructures.map((s) => s.id).toSet();
    final childrenMap = <String, List<OrgStructure>>{};
    final roots = <OrgStructure>[];

    for (final s in allStructures) {
      final pid = s.parentId;
      if (pid == null || pid.isEmpty || pid == s.id || !validIds.contains(pid)) {
        roots.add(s);
      } else {
        childrenMap.putIfAbsent(pid, () => []).add(s);
      }
    }

    // Pre-compute direct member counts per structure
    final directCountMap = <String, int>{};
    for (final e in provider.employees) {
      if (e.structureId != null && e.structureId!.isNotEmpty) {
        directCountMap[e.structureId!] =
            (directCountMap[e.structureId!] ?? 0) + 1;
      }
    }
    final empById = {for (final e in provider.employees) e.id: e};

    int subtreeMembers(String id, Set<String> seen) {
      if (!seen.add(id)) return 0;
      int sum = directCountMap[id] ?? 0;
      for (final ch in childrenMap[id] ?? const <OrgStructure>[]) {
        sum += subtreeMembers(ch.id, seen);
      }
      return sum;
    }

    final lineColor = isDark
        ? Colors.white.withValues(alpha: 0.24)
        : const Color(0xFF94A3B8);
    final isRtl = Directionality.of(context) == TextDirection.rtl;

    Widget buildSubtree(OrgStructure node, int depth, Set<String> visited) {
      if (!visited.add(node.id)) return const SizedBox.shrink();
      final children = childrenMap[node.id] ?? const <OrgStructure>[];
      final isCollapsed = _collapsedIds.contains(node.id);
      final showChildren = children.isNotEmpty && !isCollapsed;

      final isMatch = searchQuery.isNotEmpty &&
          node.name.toLowerCase().contains(searchQuery);
      final totalInBranch = subtreeMembers(node.id, {});
      final directCount = directCountMap[node.id] ?? 0;
      final supervisor = (node.supervisorId != null &&
              node.supervisorId!.isNotEmpty)
          ? empById[node.supervisorId!]
          : null;

      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildOrgChartNodeCard(
            context: context,
            node: node,
            depth: depth,
            directCount: directCount,
            totalInBranch: totalInBranch,
            childCount: children.length,
            isCollapsed: isCollapsed,
            isMatch: isMatch,
            supervisor: supervisor,
            provider: provider,
            isDark: isDark,
          ),
          if (showChildren) ...[
            CustomPaint(
              size: const Size(2, 22),
              painter: _VerticalStemPainter(color: lineColor),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: List.generate(children.length, (i) {
                final child = children[i];
                final isFirst = i == 0;
                final isLast = i == children.length - 1;
                return IntrinsicWidth(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: 22,
                        child: CustomPaint(
                          painter: _TopBranchPainter(
                            color: lineColor,
                            drawLeft: children.length > 1 &&
                                (isRtl ? !isLast : !isFirst),
                            drawRight: children.length > 1 &&
                                (isRtl ? !isFirst : !isLast),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: buildSubtree(child, depth + 1, Set<String>.from(visited)),
                      ),
                    ],
                  ),
                );
              }),
            ),
          ],
        ],
      );
    }

    // Wrap multiple root departments cleanly under a Company Root card
    final Widget treeRoot;
    if (roots.length == 1) {
      treeRoot = buildSubtree(roots.first, 0, {});
    } else {
      final companyName = provider.companyProfile?.name.isNotEmpty == true
          ? provider.companyProfile!.name
          : provider.currentCompanyCode.toUpperCase();
      final totalStaff = provider.employees
          .where((e) => !AttendanceProvider.isSystemAdminAccount(e))
          .length;

      treeRoot = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildCompanyRootCard(
            companyName: companyName,
            deptCount: allStructures.length,
            staffCount: totalStaff,
            provider: provider,
            isDark: isDark,
          ),
          if (roots.isNotEmpty) ...[
            CustomPaint(
              size: const Size(2, 24),
              painter: _VerticalStemPainter(color: lineColor),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: List.generate(roots.length, (i) {
                final rNode = roots[i];
                final isFirst = i == 0;
                final isLast = i == roots.length - 1;
                return IntrinsicWidth(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: 22,
                        child: CustomPaint(
                          painter: _TopBranchPainter(
                            color: lineColor,
                            drawLeft: roots.length > 1 &&
                                (isRtl ? !isLast : !isFirst),
                            drawRight: roots.length > 1 &&
                                (isRtl ? !isFirst : !isLast),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: buildSubtree(rNode, 0, {}),
                      ),
                    ],
                  ),
                );
              }),
            ),
          ],
        ],
      );
    }

    final canvasBg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);

    return Container(
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      decoration: BoxDecoration(
        color: canvasBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor, width: 1.2),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(
            dragDevices: {
              PointerDeviceKind.touch,
              PointerDeviceKind.mouse,
              PointerDeviceKind.trackpad,
            },
          ),
          child: InteractiveViewer(
            transformationController: _transformCtrl,
            constrained: false,
            boundaryMargin: const EdgeInsets.all(400),
            minScale: 0.35,
            maxScale: 1.8,
            onInteractionEnd: (_) {
              final s = _transformCtrl.value.getMaxScaleOnAxis();
              if ((s - _zoom).abs() > 0.01) {
                setState(() => _zoom = s);
              }
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 36),
              child: treeRoot,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCompanyRootCard({
    required String companyName,
    required int deptCount,
    required int staffCount,
    required AttendanceProvider provider,
    required bool isDark,
  }) {
    final bg = isDark ? const Color(0xFF1E293B) : const Color(0xFF0F172A);
    return Container(
      width: 268,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFF00E5CE).withValues(alpha: 0.55),
          width: 1.6,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: isDark ? 0.45 : 0.22),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: const Color(0xFF00E5CE).withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(
              Icons.business_rounded,
              color: Color(0xFF00E5CE),
              size: 23,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  companyName,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Text(
                  '$deptCount ${provider.translate('total_departments_label')} • $staffCount ${provider.translate('direct_members')}',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 11.5,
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

  Widget _buildOrgChartNodeCard({
    required BuildContext context,
    required OrgStructure node,
    required int depth,
    required int directCount,
    required int totalInBranch,
    required int childCount,
    required bool isCollapsed,
    required bool isMatch,
    required CompanyEmployee? supervisor,
    required AttendanceProvider provider,
    required bool isDark,
  }) {
    final accent = _levelColors[depth % _levelColors.length];
    final cardBg = isDark ? const Color(0xFF141E30) : Colors.white;
    final borderColor = isMatch
        ? const Color(0xFFF59E0B)
        : (isDark
            ? Colors.white.withValues(alpha: 0.10)
            : const Color(0xFFE2E8F0));
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subColor = isDark ? Colors.white60 : const Color(0xFF64748B);

    return Container(
      width: 228,
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: isMatch ? 2.0 : 1.1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.06),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Colored Depth Top Accent Strip
          Container(height: 4, color: accent),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Title Row + Edit / Delete
                Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(Icons.account_tree_rounded, color: accent, size: 15),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        node.name,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                          color: textColor,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () {
                        if (widget.onEdit != null) {
                          widget.onEdit!(node);
                        } else {
                          showStructureDialog(context, structure: node);
                        }
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(
                          Icons.edit_outlined,
                          size: 15,
                          color: isDark ? Colors.white60 : const Color(0xFF475569),
                        ),
                      ),
                    ),
                    InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () {
                        if (widget.onDelete != null) {
                          widget.onDelete!(node.id);
                        } else {
                          _showDeleteConfirm(context, node.id, provider);
                        }
                      },
                      child: const Padding(
                        padding: EdgeInsets.all(4),
                        child: Icon(
                          Icons.delete_outline,
                          size: 15,
                          color: Color(0xFFEF4444),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // Supervisor
                Row(
                  children: [
                    Icon(
                      Icons.shield_outlined,
                      size: 13,
                      color: supervisor != null ? const Color(0xFF8B5CF6) : subColor,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        supervisor != null
                            ? supervisor.name
                            : provider.translate('no_supervisor'),
                        style: TextStyle(fontSize: 11.5, color: subColor),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),

                // Footer Row: Members count + Add Sub + Collapse toggle
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        childCount > 0 && totalInBranch != directCount
                            ? '$directCount / $totalInBranch'
                            : '$directCount ${provider.translate('direct_members')}',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: accent,
                        ),
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Tooltip(
                          message: provider.translate('add_sub_structure'),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: () => showStructureDialog(
                              context,
                              initialParentId: node.id,
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981).withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: const Color(0xFF10B981).withValues(alpha: 0.35),
                                ),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.add_rounded, size: 13, color: Color(0xFF10B981)),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (childCount > 0) ...[
                          const SizedBox(width: 4),
                          InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: () {
                              setState(() {
                                if (isCollapsed) {
                                  _collapsedIds.remove(node.id);
                                } else {
                                  _collapsedIds.add(node.id);
                                }
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.08)
                                    : const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '$childCount',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.bold,
                                      color: textColor,
                                    ),
                                  ),
                                  Icon(
                                    isCollapsed
                                        ? Icons.keyboard_arrow_down_rounded
                                        : Icons.keyboard_arrow_up_rounded,
                                    size: 14,
                                    color: textColor,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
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
  }

  Widget _buildStructureCard(
    BuildContext context,
    OrgStructure structure,
    AttendanceProvider provider,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subtextColor = isDark ? Colors.white60 : const Color(0xFF64748B);

    final assignedEmployees = provider.employees
        .where((e) => e.structureId == structure.id)
        .toList();
    final empCount = assignedEmployees.length;

    CompanyEmployee? supervisor;
    if (structure.supervisorId != null && structure.supervisorId!.isNotEmpty) {
      try {
        supervisor = provider.employees.firstWhere((e) => e.id == structure.supervisorId);
      } catch (_) {}
    }

    OrgStructure? parent;
    if (structure.parentId != null && structure.parentId!.isNotEmpty) {
      try {
        parent = provider.structures.firstWhere((s) => s.id == structure.parentId);
      } catch (_) {}
    }

    final hasGeofence = structure.latitude != null && structure.longitude != null;

    return GlassContainer(
      borderRadius: 16,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Top Row: Icon badge + Title + Actions
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: const Color(0xFF2E65FF).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xFF2E65FF).withValues(alpha: 0.25),
                  ),
                ),
                child: const Icon(
                  Icons.account_tree_rounded,
                  color: Color(0xFF2E65FF),
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      structure.name,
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
                      parent != null && parent.name.isNotEmpty
                          ? 'Parent: ${parent.name}'
                          : 'Root Department',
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
                    message: 'Edit Structure',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () {
                        if (widget.onEdit != null) {
                          widget.onEdit!(structure);
                        } else {
                          showStructureDialog(context, structure: structure);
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
                    message: 'Delete Structure',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () {
                        if (widget.onDelete != null) {
                          widget.onDelete!(structure.id);
                        } else {
                          _showDeleteConfirm(context, structure.id, provider);
                        }
                      },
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

          // Divider
          Divider(
            height: 16,
            thickness: 1,
            color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.06),
          ),

          // Details Grid (Location & GPS, Workforce & Supervisor)
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  // Location Chip
                  Expanded(
                    child: _buildInfoChip(
                      icon: Icons.location_on_outlined,
                      iconColor: const Color(0xFF06B6D4),
                      label: structure.location.isNotEmpty ? structure.location : 'No location',
                      isDark: isDark,
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Geofence Chip
                  Expanded(
                    child: _buildInfoChip(
                      icon: hasGeofence ? Icons.radar_rounded : Icons.location_off_outlined,
                      iconColor: hasGeofence ? const Color(0xFF10B981) : Colors.grey,
                      label: hasGeofence
                          ? '${structure.radius?.round() ?? 100}m Geofence'
                          : 'No GPS Set',
                      isDark: isDark,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  // Workforce & Capacity Chip
                  Expanded(
                    child: _buildInfoChip(
                      icon: Icons.people_alt_outlined,
                      iconColor: const Color(0xFF2E65FF),
                      label: '$empCount Members${structure.capacity > 0 ? " / ${structure.capacity}" : ""}',
                      isDark: isDark,
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Supervisor Chip
                  Expanded(
                    child: _buildInfoChip(
                      icon: Icons.shield_outlined,
                      iconColor: supervisor != null ? const Color(0xFF8B5CF6) : Colors.grey,
                      label: supervisor != null ? supervisor.name : 'No Supervisor',
                      isDark: isDark,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInfoChip({
    required IconData icon,
    required Color iconColor,
    required String label,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.04)
            : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.05),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: iconColor),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white70 : const Color(0xFF334155),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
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
            Icons.account_tree_outlined,
            size: 64,
            color: isDark ? Colors.white24 : Colors.grey.shade300,
          ),
          const SizedBox(height: 16),
          Text(
            'No Organizational Structures Found',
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

  void _showDeleteConfirm(BuildContext context, String id, AttendanceProvider provider) {
    showGlassDialog(
      context: context,
      title: '${provider.translate('delete')} ${provider.translate('structures')}',
      subtitle: provider.translate('delete_confirm_title'),
      icon: Icons.delete_outline,
      content: Text(provider.translate('delete_confirm_desc')),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(provider.translate('cancel')),
        ),
        NeuButton(
          onPressed: () {
            provider.deleteStructure(id);
            Navigator.pop(context);
          },
          variant: NeuButtonVariant.danger,
          label: provider.translate('delete'),
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 16),
        ),
      ],
    );
  }
}

class _VerticalStemPainter extends CustomPainter {
  final Color color;
  _VerticalStemPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.8
      ..style = PaintingStyle.stroke;
    final x = size.width / 2;
    canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
  }

  @override
  bool shouldRepaint(covariant _VerticalStemPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _TopBranchPainter extends CustomPainter {
  final Color color;
  final bool drawLeft;
  final bool drawRight;

  _TopBranchPainter({
    required this.color,
    required this.drawLeft,
    required this.drawRight,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.8
      ..style = PaintingStyle.stroke;
    final cx = size.width / 2;
    if (drawLeft) {
      canvas.drawLine(const Offset(0, 0), Offset(cx, 0), paint);
    }
    if (drawRight) {
      canvas.drawLine(Offset(cx, 0), Offset(size.width, 0), paint);
    }
    // Vertical stem down into the child card
    canvas.drawLine(Offset(cx, 0), Offset(cx, size.height), paint);
  }

  @override
  bool shouldRepaint(covariant _TopBranchPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.drawLeft != drawLeft ||
      oldDelegate.drawRight != drawRight;
}

void showStructureDialog(
  BuildContext context, {
  OrgStructure? structure,
  String? initialParentId,
}) {
  final nameController = TextEditingController(text: structure?.name ?? '');
  final locationController = TextEditingController(text: structure?.location ?? '');
  final capacityController = TextEditingController(
    text: (structure?.capacity != null && structure!.capacity > 0)
        ? structure.capacity.toString()
        : '',
  );
  final provider = Provider.of<AttendanceProvider>(context, listen: false);

  String? selectedParentId = structure?.parentId ?? initialParentId;
  String? selectedSupervisorId = structure?.supervisorId;
  double? selectedLatitude = structure?.latitude;
  double? selectedLongitude = structure?.longitude;
  double? selectedRadius = structure?.radius ?? 100.0;
  String? selectedPredefinedLocationId;

  // Match existing location if present
  if (structure != null && structure.location.isNotEmpty) {
    for (var loc in provider.locations) {
      if (loc.name.toLowerCase() == structure.location.toLowerCase()) {
        selectedPredefinedLocationId = loc.id;
        break;
      }
    }
  }

  showGlassDialog(
    context: context,
    title: structure == null ? provider.translate('add_new_structure') : provider.translate('edit_structure'),
    subtitle: provider.translate('fill_details_below'),
    icon: Icons.account_tree_outlined,
    content: StatefulBuilder(
      builder: (context, setDialogState) {
        return SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Structure Name
              TextField(
                controller: nameController,
                decoration: InputDecoration(
                  labelText: provider.translate('structure_name_label'),
                  hintText: 'e.g. Main Office, Marketing Dept',
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.corporate_fare_rounded, size: 20),
                ),
              ),
              const SizedBox(height: 14),

              // Location Preset Selector (from Company Locations if any exist)
              if (provider.locations.isNotEmpty) ...[
                DropdownButtonFormField<String?>(
                  initialValue: selectedPredefinedLocationId,
                  decoration: InputDecoration(
                    labelText: provider.translate('company_location_preset_optional'),
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.pin_drop_outlined, size: 20),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: null,
                      child: Text(provider.translate('custom_location')),
                    ),
                    ...provider.locations.map(
                      (loc) => DropdownMenuItem(
                        value: loc.id,
                        child: Text('${loc.name} (${loc.radius.round()}m)'),
                      ),
                    ),
                  ],
                  onChanged: (val) {
                    setDialogState(() {
                      selectedPredefinedLocationId = val;
                      if (val != null) {
                        final found = provider.locations.firstWhere((l) => l.id == val);
                        locationController.text = found.name;
                        selectedLatitude = found.latitude;
                        selectedLongitude = found.longitude;
                        selectedRadius = found.radius;
                      }
                    });
                  },
                ),
                const SizedBox(height: 14),
              ],

              // Location Name (free-text or prefilled)
              TextField(
                controller: locationController,
                decoration: InputDecoration(
                  labelText: provider.translate('location_eg_downtown'),
                  hintText: 'e.g. Downtown, Suly Branch, Floor 2',
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.location_on_outlined, size: 20),
                ),
              ),
              const SizedBox(height: 14),

              // GPS Geofencing Settings & Map Picker
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xFF0F172A).withValues(alpha: 0.5)
                      : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: (selectedLatitude != null && selectedLongitude != null)
                        ? const Color(0xFF10B981).withValues(alpha: 0.4)
                        : (Theme.of(context).brightness == Brightness.dark
                            ? Colors.white10
                            : const Color(0xFFE2E8F0)),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.my_location_rounded,
                          size: 18,
                          color: selectedLatitude != null ? const Color(0xFF10B981) : Colors.white70,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          provider.translate('gps_geofencing_settings'),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      selectedLatitude != null && selectedLongitude != null
                          ? 'Lat: ${selectedLatitude!.toStringAsFixed(5)}, Lng: ${selectedLongitude!.toStringAsFixed(5)} • Radius: ${selectedRadius?.round() ?? 100}m'
                          : provider.translate('no_location_set'),
                      style: TextStyle(
                        fontSize: 12,
                        color: selectedLatitude != null ? const Color(0xFF10B981) : Colors.white54,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        NeuButton(
                          icon: const Icon(Icons.map_rounded, size: 15),
                          label: provider.translate(selectedLatitude != null ? 'change_on_map' : 'pick_on_map'),
                          variant: NeuButtonVariant.navy,
                          height: 34,
                          fontSize: 12,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          onPressed: () async {
                              final result = await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => MapPickerScreen(
                                    initialLatitude: selectedLatitude ?? 33.3152,
                                    initialLongitude: selectedLongitude ?? 44.3661,
                                    initialRadius: selectedRadius ?? 100.0,
                                    fetchCurrentLocation: selectedLatitude == null,
                                  ),
                                ),
                              );
                              if (result != null) {
                                setDialogState(() {
                                  selectedLatitude = result['latitude'];
                                  selectedLongitude = result['longitude'];
                                  selectedRadius = result['radius'];
                                });
                              }
                            },
                          ),
                        if (selectedLatitude != null) ...[
                          const SizedBox(width: 8),
                          TextButton(
                            onPressed: () {
                              setDialogState(() {
                                selectedLatitude = null;
                                selectedLongitude = null;
                                selectedRadius = null;
                                selectedPredefinedLocationId = null;
                              });
                            },
                            child: Text(
                              provider.translate('clear_btn'),
                              style: const TextStyle(fontSize: 12, color: Colors.redAccent),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Capacity
              TextField(
                controller: capacityController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: provider.translate('capacity_eg_100'),
                  hintText: 'e.g. 50',
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.people_outline, size: 20),
                ),
              ),
              const SizedBox(height: 14),

              // Parent Structure Dropdown
              Builder(
                builder: (context) {
                  final structureMap = <String, OrgStructure>{};
                  for (final s in provider.structures) {
                    if (structure == null || s.id != structure.id) {
                      structureMap[s.id] = s;
                    }
                  }
                  final hasCurrentParent = selectedParentId == null ||
                      structureMap.containsKey(selectedParentId);

                  return DropdownButtonFormField<String?>(
                    key: ValueKey(selectedParentId),
                    initialValue: selectedParentId,
                    decoration: InputDecoration(
                      labelText: provider.translate('parent_structure'),
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(Icons.folder_outlined, size: 20),
                    ),
                    items: [
                      DropdownMenuItem(
                        value: null,
                        child: Text(provider.translate('none_no_parent')),
                      ),
                      if (selectedParentId != null && !hasCurrentParent)
                        DropdownMenuItem(
                          value: selectedParentId,
                          child: Text('Assigned Parent ($selectedParentId)'),
                        ),
                      ...structureMap.values.map(
                        (s) => DropdownMenuItem(
                          value: s.id,
                          child: Text(s.name),
                        ),
                      ),
                    ],
                    onChanged: (val) {
                      setDialogState(() => selectedParentId = val);
                    },
                  );
                },
              ),
              const SizedBox(height: 14),

              // Supervisor Dropdown
              Builder(
                builder: (context) {
                  final employeeMap = <String, CompanyEmployee>{};
                  for (final emp in provider.employees) {
                    employeeMap[emp.id] = emp;
                  }
                  final hasCurrentSupervisor = selectedSupervisorId == null ||
                      employeeMap.containsKey(selectedSupervisorId);

                  return DropdownButtonFormField<String?>(
                    key: ValueKey(selectedSupervisorId),
                    initialValue: selectedSupervisorId,
                    decoration: InputDecoration(
                      labelText: provider.translate('supervisor_of_structure'),
                      border: const OutlineInputBorder(),
                      prefixIcon: const Icon(Icons.shield_outlined, size: 20),
                    ),
                    items: [
                      DropdownMenuItem(
                        value: null,
                        child: Text(provider.translate('none_no_supervisor')),
                      ),
                      if (selectedSupervisorId != null && !hasCurrentSupervisor)
                        DropdownMenuItem(
                          value: selectedSupervisorId,
                          child: Text('Assigned ($selectedSupervisorId)'),
                        ),
                      ...employeeMap.values.map(
                        (emp) => DropdownMenuItem(
                          value: emp.id,
                          child: Text('${emp.name} (${emp.position.isNotEmpty ? emp.position : emp.role.toUpperCase()})'),
                        ),
                      ),
                    ],
                    onChanged: (val) {
                      setDialogState(() => selectedSupervisorId = val);
                    },
                  );
                },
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
          if (nameController.text.trim().isEmpty) return;
          final newStruct = OrgStructure(
            id: structure?.id ?? 'struct_${DateTime.now().millisecondsSinceEpoch}',
            name: nameController.text.trim(),
            location: locationController.text.trim(),
            capacity: int.tryParse(capacityController.text) ?? 0,
            parentId: selectedParentId,
            supervisorId: selectedSupervisorId,
            latitude: selectedLatitude,
            longitude: selectedLongitude,
            radius: selectedRadius,
          );
          if (structure == null) {
            provider.addStructure(newStruct);
          } else {
            provider.updateStructure(newStruct);
          }
          Navigator.pop(context);
        },
      ),
    ],
  );
}
