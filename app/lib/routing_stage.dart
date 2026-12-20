import 'dart:math' as math;

import 'package:flutter/material.dart';

const Color _stageBg = Color(0xFF030303);
const Color _stageBar = Color(0xFF171717);
const Color _stageCard = Color(0xFF1B1B1B);
const Color _stageWire = Color(0xFFD7D7D7);
const Color _stageAccent = Color(0xFFF4D21C);
const Color _stageLit = Color(0xFF50ACB8);

/// Every grid cell, add tile and output uses the same box. This keeps the
/// 4x8 grid, its icons and the signal points on one shared geometry.
const double _tileSize = 48;
const double _iconSize = 24;
const double _topBarLeft = 6;
const double _cardLeft = 4;
const double _cardWidth = 44;
const double _wireStartX = 50;

/// Two coordinate sets for the routing canvas. Both use the same tile size.
class _StageLayout {
  const _StageLayout({
    required this.width,
    required this.height,
    required this.main0Y,
    required this.branch0Y,
    required this.main1Y,
    required this.branch1Y,
    required this.outputX,
    required this.outputLabelX,
    required this.main0Centers,
    required this.branch0Centers,
    required this.main1Centers,
    required this.branch1Centers,
    required this.branchHitSize,
    required this.isCompact,
  });

  final double width;
  final double height;
  final double main0Y;
  final double branch0Y;
  final double main1Y;
  final double branch1Y;
  final double outputX;
  final double outputLabelX;
  final List<double> main0Centers;
  final List<double> branch0Centers;
  final List<double> main1Centers;
  final List<double> branch1Centers;
  final double branchHitSize;
  final bool isCompact;

  double get topBarTop => isCompact ? 2 : 6;
  double get topBarWidth => width - _topBarLeft * 2;
  double get topBarHeight => isCompact ? 46 : 36;
  double get outputLabelWidth => width - outputLabelX;

  double centerY(int row) => switch (row) {
        0 => main0Y,
        1 => branch0Y,
        2 => main1Y,
        _ => branch1Y,
      };

  List<double> centersFor(int row) => switch (row) {
        0 => main0Centers,
        1 => branch0Centers,
        2 => main1Centers,
        _ => branch1Centers,
      };

  double mainY(int group) => group == 0 ? main0Y : main1Y;
  double branchY(int group) => group == 0 ? branch0Y : branch1Y;

  /// X position of a splitter/mixer column gap. 0 is before column 0 and 8
  /// is after column 7, just before the output block.
  double gapX(int column, List<double> centers) {
    final c = column.clamp(0, centers.length).toInt();
    if (c == 0) {
      return (_wireStartX + (centers.first - _tileSize / 2)) / 2;
    }
    if (c >= centers.length) {
      return ((centers.last + _tileSize / 2) +
              (outputX - _tileSize / 2)) /
          2;
    }
    return (centers[c - 1] + centers[c]) / 2;
  }

  double gapStep(List<double> centers) {
    if (centers.length < 2) return 74;
    return centers[1] - centers[0];
  }

  static const regular = _StageLayout(
    width: 900,
    height: 396,
    main0Y: 76,
    branch0Y: 164,
    main1Y: 252,
    branch1Y: 340,
    outputX: 800,
    outputLabelX: 824,
    main0Centers: [96, 184, 272, 360, 448, 536, 624, 712],
    branch0Centers: [96, 184, 272, 360, 448, 536, 624, 712],
    main1Centers: [96, 184, 272, 360, 448, 536, 624, 712],
    branch1Centers: [96, 184, 272, 360, 448, 536, 624, 712],
    branchHitSize: 40,
    isCompact: false,
  );

  static const compact = _StageLayout(
    width: 760,
    height: 344,
    main0Y: 78,
    branch0Y: 154,
    main1Y: 230,
    branch1Y: 306,
    outputX: 680,
    outputLabelX: 706,
    main0Centers: [74, 148, 222, 296, 370, 444, 518, 592],
    branch0Centers: [74, 148, 222, 296, 370, 444, 518, 592],
    main1Centers: [74, 148, 222, 296, 370, 444, 518, 592],
    branch1Centers: [74, 148, 222, 296, 370, 444, 518, 592],
    branchHitSize: 52,
    isCompact: true,
  );
}

const List<String> _bankLetters = ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H'];

/// One icon-only block in the routing diagram.
class RoutingStageBlock {
  const RoutingStageBlock({
    required this.id,
    required this.label,
    required this.color,
    required this.enabled,
    required this.selected,
    this.icon,
    this.output = false,
  });

  final String id;
  final String label;
  final Color color;
  final bool enabled;
  final bool selected;
  final IconData? icon;
  final bool output;
}

/// The routing canvas: a 4x8 grid with a shared tile geometry, four outputs,
/// and Quad Cortex style splitter/mixer paths between rows 1-2 and 3-4.
class RoutingStage extends StatelessWidget {
  const RoutingStage({
    super.key,
    required this.chain,
    required this.outputs,
    required this.selectedSlot,
    required this.activeCode,
    required this.activeName,
    required this.selectedBank,
    required this.showAllBanks,
    required this.triggerKey,
    required this.branchClosed,
    required this.splitColumns,
    required this.mixerColumns,
    this.separateB = const [false, false],
    required this.onSlotTap,
    required this.onEmptySlotTap,
    required this.onOutputTap,
    required this.onAddTap,
    required this.onToggleBranch,
    required this.onSplitChanged,
    required this.onMixerChanged,
    this.onMixerLongPress,
    required this.onPresetTap,
    required this.onSave,
    required this.onPrevious,
    required this.onNext,
    required this.onBankSelected,
    required this.onAllBanks,
    required this.onMenuAction,
    this.onMoveSlot,
    this.litSwitches = const {},
    this.allBanksLabel = 'All',
    this.allBanksSubLabel = 'BANKS',
  });

  final List<RoutingStageBlock?> chain;
  final List<RoutingStageBlock> outputs;
  final int? selectedSlot;
  final String activeCode;
  final String activeName;
  final String selectedBank;
  final bool showAllBanks;
  final GlobalKey triggerKey;
  final List<bool> branchClosed;

  /// Splitter and mixer gap positions for each row pair (rows 1-2 and 3-4).
  final List<int> splitColumns;
  final List<int> mixerColumns;
  final List<bool> separateB;

  final ValueChanged<int> onSlotTap;
  final ValueChanged<int> onEmptySlotTap;
  final ValueChanged<int> onOutputTap;
  final VoidCallback onAddTap;
  final ValueChanged<int> onToggleBranch;
  final void Function(int group, int column) onSplitChanged;
  final void Function(int group, int column) onMixerChanged;
  final ValueChanged<int>? onMixerLongPress;
  final VoidCallback onPresetTap;
  final VoidCallback onSave;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final ValueChanged<String> onBankSelected;
  final VoidCallback onAllBanks;
  final ValueChanged<String> onMenuAction;
  final void Function(int from, int to)? onMoveSlot;
  final Set<String> litSwitches;
  final String allBanksLabel;
  final String allBanksSubLabel;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: _stageBg,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final useCompact = constraints.maxHeight < 400 ||
              (constraints.maxHeight < 560 && constraints.maxWidth < 830);
          final layout =
              useCompact ? _StageLayout.compact : _StageLayout.regular;
          return Padding(
            padding: EdgeInsets.all(layout.isCompact ? 4 : 8),
            child: FittedBox(
              fit: BoxFit.contain,
              child: SizedBox(
                width: layout.width,
                height: layout.height,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          key: const ValueKey('routing-wires'),
                          painter: _RoutingWirePainter(
                            layout: layout,
                            branchClosed: branchClosed,
                            splitColumns: splitColumns,
                            mixerColumns: mixerColumns,
                            separateB: separateB,
                          ),
                        ),
                      ),
                    ),
                    _laneCard('In', '1', layout.main0Y),
                    _lanePlusCard(0, layout.branch0Y),
                    _laneCard('In', '2', layout.main1Y),
                    _lanePlusCard(1, layout.branch1Y),
                    for (var i = 0; i < 8; i++)
                      _blockAt(
                        slot: i,
                        centerX: layout.main0Centers[i],
                        centerY: layout.main0Y,
                        rowOffset: 0,
                        index: i,
                      ),
                    for (var i = 0; i < 8; i++)
                      _blockAt(
                        slot: 8 + i,
                        centerX: layout.branch0Centers[i],
                        centerY: layout.branch0Y,
                        rowOffset: 8,
                        index: i,
                      ),
                    for (var i = 0; i < 8; i++)
                      _blockAt(
                        slot: 16 + i,
                        centerX: layout.main1Centers[i],
                        centerY: layout.main1Y,
                        rowOffset: 16,
                        index: i,
                      ),
                    for (var i = 0; i < 8; i++)
                      _blockAt(
                        slot: 24 + i,
                        centerX: layout.branch1Centers[i],
                        centerY: layout.branch1Y,
                        rowOffset: 24,
                        index: i,
                      ),
                    _outputBlock(0, layout.main0Y, layout),
                    _outputBlock(1, layout.branch0Y, layout),
                    _outputBlock(2, layout.main1Y, layout),
                    _outputBlock(3, layout.branch1Y, layout),
                    _outputLabel(0, layout.main0Y, layout),
                    _outputLabel(1, layout.branch0Y, layout),
                    _outputLabel(2, layout.main1Y, layout),
                    _outputLabel(3, layout.branch1Y, layout),
                    for (var group = 0; group < 2; group++) ..._pathNodes(
                      group,
                      layout,
                    ),
                    Positioned(
                      top: layout.topBarTop,
                      left: _topBarLeft,
                      width: layout.topBarWidth,
                      height: layout.topBarHeight,
                      child: _RoutingTopBar(
                        layout: layout,
                        activeCode: activeCode,
                        activeName: activeName,
                        selectedBank: selectedBank,
                        showAllBanks: showAllBanks,
                        litSwitches: litSwitches,
                        allBanksLabel: allBanksLabel,
                        allBanksSubLabel: allBanksSubLabel,
                        triggerKey: triggerKey,
                        onPresetTap: onPresetTap,
                        onSave: onSave,
                        onPrevious: onPrevious,
                        onNext: onNext,
                        onBankSelected: onBankSelected,
                        onAllBanks: onAllBanks,
                        onMenuAction: onMenuAction,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  List<Widget> _pathNodes(int group, _StageLayout layout) {
    final mainCenters = layout.centersFor(group * 2);
    final branchCenters = layout.centersFor(group * 2 + 1);
    final splitCol = splitColumns[group].clamp(0, 7).toInt();
    final mixCol = mixerColumns[group]
        .clamp(splitCol, 8)
        .toInt();
    final splitX = layout.gapX(splitCol, mainCenters);
    final mixX = layout.gapX(mixCol, branchCenters);
    final closed = branchClosed[group];
    return [
      Positioned(
        left: splitX - layout.branchHitSize / 2,
        top: layout.mainY(group) - layout.branchHitSize / 2,
        child: _PathToken(
          key: ValueKey('rig-split-node-$group'),
          label: 'S',
          tooltip: 'Split point · drag to move',
          color: closed ? const Color(0xFF6A6A6A) : _stageAccent,
          hitSize: layout.branchHitSize,
          initialColumn: splitCol,
          minColumn: 0,
          maxColumn: mixCol,
          step: layout.gapStep(mainCenters),
          onColumnChanged: (column) => onSplitChanged(group, column),
        ),
      ),
      Positioned(
        left: mixX - layout.branchHitSize / 2,
        top: layout.branchY(group) - layout.branchHitSize / 2,
        child: _PathToken(
          key: ValueKey('rig-remove-branch-$group'),
          // The mixer token also mutes and reopens the parallel path.
          label: closed ? null : 'M',
          icon: closed ? Icons.power_settings_new_rounded : null,
          tooltip: closed ? 'Reopen branch' : 'Close branch',
          color: closed ? const Color(0xFF6A6A6A) : const Color(0xFFC9C9C9),
          hitSize: layout.branchHitSize,
          initialColumn: mixCol,
          minColumn: splitCol,
          maxColumn: 8,
          step: layout.gapStep(branchCenters),
          onTap: () => onToggleBranch(group),
          onLongPress: onMixerLongPress == null
              ? null
              : () => onMixerLongPress!(group),
          onColumnChanged: (column) => onMixerChanged(group, column),
        ),
      ),
    ];
  }

  Widget _laneCard(String topLabel, String bottomLabel, double centerY) {
    return Positioned(
      left: _cardLeft,
      top: centerY - _tileSize / 2,
      width: _cardWidth,
      height: _tileSize,
      child: Container(
        decoration: BoxDecoration(
          color: _stageCard,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              topLabel,
              style: const TextStyle(
                color: Color(0xFFD4D4D4),
                fontSize: 9.5,
                fontWeight: FontWeight.w500,
                height: 1.0,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              bottomLabel,
              style: const TextStyle(
                color: Color(0xFFF2F2F2),
                fontSize: 13,
                fontWeight: FontWeight.w800,
                height: 1.0,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _lanePlusCard(int group, double centerY) {
    return Positioned(
      left: _cardLeft,
      top: centerY - _tileSize / 2,
      width: _cardWidth,
      height: _tileSize,
      child: Material(
        key: ValueKey('rig-add-branch-$group'),
        color: _stageCard,
        borderRadius: BorderRadius.circular(9),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onAddTap,
          child: const Center(
            child: Icon(Icons.add_rounded, color: Color(0xFFD6D6D6), size: 25),
          ),
        ),
      ),
    );
  }

  Widget _blockAt({
    required int slot,
    required double centerX,
    required double centerY,
    required int rowOffset,
    required int index,
  }) {
    final block = chain[slot];
    final tile = _SignalBlockTile(
      key: ValueKey('rig-block-${block?.id ?? 'empty'}-$rowOffset-$index'),
      block: block,
      onTap: block == null
          ? () => onEmptySlotTap(slot)
          : () => onSlotTap(slot),
    );
    final canMove = onMoveSlot != null && slot != 0;
    final child = DragTarget<int>(
      key: ValueKey('rig-slot-$slot'),
      onWillAcceptWithDetails: (details) =>
          canMove && details.data != slot,
      onAcceptWithDetails: (details) => onMoveSlot!(details.data, slot),
      builder: (context, candidates, rejected) {
        final moving = block != null && canMove
            ? Draggable<int>(
                data: slot,
                rootOverlay: true,
                feedback: Material(
                  type: MaterialType.transparency,
                  child: _SignalBlockTile(
                    key: const ValueKey('rig-drag-feedback'),
                    block: block,
                    onTap: () {},
                  ),
                ),
                childWhenDragging: Opacity(opacity: 0.25, child: tile),
                child: tile,
              )
            : tile;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            moving,
            if (candidates.isNotEmpty)
              Positioned(
                left: -4,
                top: -4,
                right: -4,
                bottom: -4,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _stageAccent, width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: _stageAccent.withValues(alpha: 0.45),
                          blurRadius: 12,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
    return Positioned(
      left: centerX - _tileSize / 2,
      top: centerY - _tileSize / 2,
      child: child,
    );
  }

  Widget _outputBlock(int group, double centerY, _StageLayout layout) {
    return Positioned(
      left: layout.outputX - _tileSize / 2,
      top: centerY - _tileSize / 2,
      child: _SignalBlockTile(
        key: ValueKey('rig-output-$group'),
        block: outputs[group],
        onTap: () => onOutputTap(group),
      ),
    );
  }

  Widget _outputLabel(int group, double centerY, _StageLayout layout) {
    final parts = outputs[group].label.trim().split(' ');
    final topLabel = parts.length > 1
        ? parts.sublist(0, parts.length - 1).join(' ')
        : outputs[group].label;
    final bottomLabel = parts.length > 1 ? parts.last : '';
    return Positioned(
      left: layout.outputLabelX,
      top: centerY - 17,
      width: layout.outputLabelWidth,
      child: IgnorePointer(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              topLabel,
              maxLines: 1,
              overflow: TextOverflow.clip,
              style: const TextStyle(
                color: Color(0xFFD4D4D4),
                fontSize: 10.5,
                fontWeight: FontWeight.w500,
                height: 1.05,
              ),
            ),
            Text(
              bottomLabel,
              maxLines: 1,
              overflow: TextOverflow.clip,
              style: const TextStyle(
                color: Color(0xFFF2F2F2),
                fontSize: 13,
                fontWeight: FontWeight.w800,
                height: 1.12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PathToken extends StatefulWidget {
  const _PathToken({
    super.key,
    required this.label,
    required this.tooltip,
    required this.color,
    required this.hitSize,
    required this.initialColumn,
    required this.minColumn,
    required this.maxColumn,
    required this.step,
    required this.onColumnChanged,
    this.icon,
    this.onTap,
    this.onLongPress,
  });

  final String? label;
  final IconData? icon;
  final String tooltip;
  final Color color;
  final double hitSize;
  final int initialColumn;
  final int minColumn;
  final int maxColumn;
  final double step;
  final ValueChanged<int> onColumnChanged;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  State<_PathToken> createState() => _PathTokenState();
}

class _PathTokenState extends State<_PathToken> {
  double _dragDx = 0;
  int _startColumn = 0;
  int _lastColumn = 0;

  void _startDrag(DragStartDetails _) {
    _dragDx = 0;
    _startColumn = widget.initialColumn;
    _lastColumn = widget.initialColumn;
  }

  void _updateDrag(DragUpdateDetails details) {
    _dragDx += details.delta.dx;
    final step = widget.step <= 0 ? 1.0 : widget.step;
    final offset = (_dragDx / step).round();
    final next = (_startColumn + offset)
        .clamp(widget.minColumn, widget.maxColumn)
        .toInt();
    if (next != _lastColumn) {
      _lastColumn = next;
      widget.onColumnChanged(next);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: SizedBox(
        width: widget.hitSize,
        height: widget.hitSize,
        child: Center(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            onLongPress: widget.onLongPress,
            onHorizontalDragStart: _startDrag,
            onHorizontalDragUpdate: _updateDrag,
            child: Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: widget.color,
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0x66000000), width: 1),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x66000000),
                    blurRadius: 4,
                    offset: Offset(0, 1),
                  ),
                ],
              ),
              child: widget.icon != null
                  ? Icon(widget.icon, size: 13, color: const Color(0xFF141414))
                  : Text(
                      widget.label ?? '',
                      style: const TextStyle(
                        color: Color(0xFF141414),
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        height: 1.0,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RoutingTopBar extends StatelessWidget {
  const _RoutingTopBar({
    required this.layout,
    required this.activeCode,
    required this.activeName,
    required this.selectedBank,
    required this.showAllBanks,
    required this.litSwitches,
    required this.allBanksLabel,
    required this.allBanksSubLabel,
    required this.triggerKey,
    required this.onPresetTap,
    required this.onSave,
    required this.onPrevious,
    required this.onNext,
    required this.onBankSelected,
    required this.onAllBanks,
    required this.onMenuAction,
  });

  final _StageLayout layout;
  final String activeCode;
  final String activeName;
  final String selectedBank;
  final bool showAllBanks;
  final Set<String> litSwitches;
  final String allBanksLabel;
  final String allBanksSubLabel;
  final GlobalKey triggerKey;
  final VoidCallback onPresetTap;
  final VoidCallback onSave;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final ValueChanged<String> onBankSelected;
  final VoidCallback onAllBanks;
  final ValueChanged<String> onMenuAction;

  @override
  Widget build(BuildContext context) {
    final compact = layout.isCompact;
    final barHeight = layout.topBarHeight;
    final stepWidth = compact ? 38.0 : 31.0;
    final saveWidth = compact ? 36.0 : 30.0;
    final menuWidth = compact ? 30.0 : 27.0;
    final bankWidth = compact ? 25.0 : 25.0;
    final bankHeight = compact ? 34.0 : 30.0;
    final allWidth = compact ? 28.0 : 31.0;
    final allHeight = compact ? 34.0 : 31.0;
    return Material(
      color: _stageBar,
      borderRadius: BorderRadius.circular(5),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          _TopIconButton(
            icon: Icons.chevron_left_rounded,
            tooltip: 'Previous preset',
            onTap: onPrevious,
            width: stepWidth,
            height: barHeight,
            iconSize: compact ? 23 : 19,
          ),
          _TopIconButton(
            icon: Icons.chevron_right_rounded,
            tooltip: 'Next preset',
            onTap: onNext,
            width: stepWidth,
            height: barHeight,
            iconSize: compact ? 23 : 19,
          ),
          Container(
            width: 1,
            height: compact ? 22 : 17,
            color: const Color(0x1FFFFFFF),
            margin: const EdgeInsets.symmetric(horizontal: 4),
          ),
          Expanded(
            child: Tooltip(
              message: 'Choose preset',
              child: InkWell(
                key: triggerKey,
                onTap: onPresetTap,
                child: SizedBox(
                  height: barHeight,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Row(
                      children: [
                        Text(
                          activeCode,
                          style: const TextStyle(
                            color: Color(0xFFAAB4BF),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.2,
                          ),
                        ),
                        SizedBox(width: compact ? 4 : 6),
                        Expanded(
                          child: Text(
                            activeName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFFF0F0F0),
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.1,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.arrow_drop_down_rounded,
                          color: const Color(0xFFA8A8A8),
                          size: compact ? 20 : 19,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          _TopIconButton(
            key: const ValueKey('preset-save-button'),
            icon: Icons.save_rounded,
            tooltip: 'Save preset',
            onTap: onSave,
            width: saveWidth,
            height: barHeight,
            iconSize: compact ? 21 : 19,
          ),
          SizedBox(
            width: menuWidth,
            height: barHeight,
            child: PopupMenuButton<String>(
              tooltip: 'Preset options',
              padding: EdgeInsets.zero,
              position: PopupMenuPosition.under,
              color: const Color(0xFF1B1B1B),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              icon: Icon(
                Icons.more_vert_rounded,
                color: const Color(0xFFBDBDBD),
                size: compact ? 22 : 18,
              ),
              onSelected: onMenuAction,
              itemBuilder: (context) => const [
                PopupMenuItem<String>(
                  key: ValueKey('preset-menu-add'),
                  value: 'add',
                  height: 38,
                  child: Text('Add preset', style: TextStyle(fontSize: 12)),
                ),
                PopupMenuItem<String>(
                  key: ValueKey('preset-menu-delete'),
                  value: 'delete',
                  height: 38,
                  child: Text('Delete current preset', style: TextStyle(fontSize: 12)),
                ),
                PopupMenuItem<String>(
                  value: 'rename',
                  height: 38,
                  child: Text('Rename preset', style: TextStyle(fontSize: 12)),
                ),
                PopupMenuItem<String>(
                  value: 'refresh',
                  height: 38,
                  child: Text(
                    'Refresh presets',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: compact ? 5 : 7),
          for (final letter in _bankLetters)
            _bankButton(letter, bankWidth, bankHeight, compact),
          Container(
            width: 1,
            height: compact ? 22 : 18,
            color: const Color(0x1FFFFFFF),
            margin: const EdgeInsets.only(left: 5, right: 6),
          ),
          Material(
            color: showAllBanks ? const Color(0xFF2B2B2B) : Colors.transparent,
            borderRadius: BorderRadius.circular(4),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: const ValueKey('preset-bank-All'),
              onTap: onAllBanks,
              child: SizedBox(
                width: allWidth,
                height: allHeight,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          allBanksLabel,
                          style: const TextStyle(
                            color: Color(0xFFE4E4E4),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            height: 1.0,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          allBanksSubLabel,
                          style: const TextStyle(
                            color: Color(0xFF8F8F8F),
                            fontSize: 5.6,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.35,
                            height: 1.0,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          SizedBox(width: compact ? 3 : 4),
        ],
      ),
    );
  }

  Widget _bankButton(String letter, double width, double height, bool compact) {
    final selected = !showAllBanks && selectedBank == letter;
    final lit = !selected && litSwitches.contains(letter);
    final background = selected
        ? _stageAccent
        : lit
            ? _stageLit
            : const Color(0xFF262626);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1.5),
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(4),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('preset-bank-$letter'),
          onTap: () => onBankSelected(letter),
          child: SizedBox(
            width: width,
            height: height,
            child: Center(
              child: Text(
                letter,
                style: TextStyle(
                  color: selected || lit
                      ? const Color(0xFF141414)
                      : const Color(0xFFD0D0D0),
                  fontSize: compact ? 12.5 : 11.5,
                  fontWeight: FontWeight.w700,
                  height: 1.0,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TopIconButton extends StatelessWidget {
  const _TopIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.width = 31,
    this.height = 31,
    this.iconSize = 19,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final double width;
  final double height;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onTap,
          child: Center(
            child: Icon(icon, size: iconSize, color: const Color(0xFFBDBDBD)),
          ),
        ),
      ),
    );
  }
}

class _SignalBlockTile extends StatelessWidget {
  const _SignalBlockTile({super.key, required this.block, required this.onTap});

  final RoutingStageBlock? block;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final value = block;
    if (value == null) {
      return _AddTile(onTap: onTap, tooltip: 'Add an effect');
    }

    final color = value.color;
    final border = value.enabled ? color : color.withValues(alpha: 0.28);
    final fill = Color.lerp(
      const Color(0xFF080808),
      color,
      value.enabled ? (value.selected ? 0.24 : 0.15) : 0.05,
    )!;
    final iconColor = Colors.white.withValues(
      alpha: value.enabled ? (value.selected ? 1.0 : 0.92) : 0.32,
    );

    return Tooltip(
      message: value.label,
      waitDuration: const Duration(milliseconds: 450),
      child: Container(
        width: _tileSize,
        height: _tileSize,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(9),
          boxShadow: value.selected && value.enabled
              ? [
                  BoxShadow(
                    color: color.withValues(alpha: 0.32),
                    blurRadius: 12,
                    spreadRadius: 1,
                  ),
                ]
              : null,
        ),
        child: Material(
          color: fill,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(9),
            side: BorderSide(color: border, width: value.selected ? 2.8 : 2.2),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Center(
              child: value.output
                  ? _FadersIcon(color: iconColor, size: _iconSize)
                  : Icon(value.icon, color: iconColor, size: _iconSize),
            ),
          ),
        ),
      ),
    );
  }
}

class _AddTile extends StatelessWidget {
  const _AddTile({required this.onTap, required this.tooltip});

  final VoidCallback onTap;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: _stageCard,
        borderRadius: BorderRadius.circular(9),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: const SizedBox(
            width: _tileSize,
            height: _tileSize,
            child: Center(
              child: Icon(
                Icons.add_rounded,
                color: Color(0xFFD6D6D6),
                size: _iconSize,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FadersIcon extends StatelessWidget {
  const _FadersIcon({required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: Size.square(size), painter: _FadersPainter(color));
  }
}

class _FadersPainter extends CustomPainter {
  const _FadersPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final track = Paint()
      ..color = color
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    final knob = Paint()..color = color;
    final xs = [size.width * 0.17, size.width * 0.5, size.width * 0.83];
    final knobY = [size.height * 0.36, size.height * 0.66, size.height * 0.45];
    for (var i = 0; i < xs.length; i++) {
      canvas.drawLine(Offset(xs[i], 2), Offset(xs[i], size.height - 2), track);
      canvas.drawCircle(Offset(xs[i], knobY[i]), 2.6, knob);
    }
  }

  @override
  bool shouldRepaint(covariant _FadersPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _RoutingWirePainter extends CustomPainter {
  const _RoutingWirePainter({
    required this.layout,
    required this.branchClosed,
    required this.splitColumns,
    required this.mixerColumns,
    required this.separateB,
  });

  final _StageLayout layout;
  final List<bool> branchClosed;
  final List<int> splitColumns;
  final List<int> mixerColumns;
  final List<bool> separateB;

  bool _isClosed(int index) =>
      index < branchClosed.length && branchClosed[index];

  Paint _wirePaint(Color color) {
    return Paint()
      ..color = color
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final wire = _wirePaint(_stageWire);
    final closedWire = _wirePaint(const Color(0xFF565656));
    final node = Paint()..color = const Color(0xFFE6E6E6);

    for (var group = 0; group < 2; group++) {
      final mainY = layout.mainY(group);
      final branchY = layout.branchY(group);
      final centers = layout.centersFor(group * 2);
      final branchCenters = layout.centersFor(group * 2 + 1);
      final closed = _isClosed(group);
      final line = closed ? closedWire : wire;
      final splitCol =
          group < splitColumns.length ? splitColumns[group].clamp(0, 7).toInt() : 0;
      final mixCol = group < mixerColumns.length
          ? mixerColumns[group].clamp(splitCol, 8).toInt()
          : 8;
      final splitX = layout.gapX(splitCol, centers);
      final mixX = layout.gapX(mixCol, branchCenters);

      // Main path (Path A) runs straight through the row to the output block.
      canvas.drawLine(
        Offset(_wireStartX, mainY),
        Offset(layout.outputX, mainY),
        line,
      );

      // Splitter drops from Path A into Path B. When Path B has its own
      // output, the branch line runs straight to the branch output. Otherwise
      // the mixer brings Path B back to Path A with rounded corners.
      final separate = group < separateB.length && separateB[group];
      final branchPath = Path()..moveTo(splitX, mainY);
      if (separate) {
        final radius = math.min(18.0, math.max(0.0, (mixX - splitX) / 2));
        branchPath.lineTo(splitX, branchY - radius);
        if (radius > 0) {
          branchPath.quadraticBezierTo(splitX, branchY, splitX + radius, branchY);
        } else {
          branchPath.lineTo(splitX, branchY);
        }
        branchPath.lineTo(layout.outputX, branchY);
      } else if (mixX > splitX + 6) {
        final radius = math.min(18.0, (mixX - splitX) / 2);
        branchPath.lineTo(splitX, branchY - radius);
        branchPath.quadraticBezierTo(splitX, branchY, splitX + radius, branchY);
        branchPath.lineTo(mixX - radius, branchY);
        branchPath.quadraticBezierTo(mixX, branchY, mixX, branchY - radius);
        branchPath.lineTo(mixX, mainY);
      } else {
        branchPath.lineTo(splitX, branchY);
        branchPath.lineTo(mixX, branchY);
        branchPath.lineTo(mixX, mainY);
      }
      canvas.drawPath(branchPath, closed ? closedWire : wire);

      // Small junction dots under the draggable S/M tokens.
      canvas.drawCircle(Offset(splitX, mainY), 3.2, node);
      canvas.drawCircle(Offset(mixX, branchY), 3.2, node);
    }
  }

  @override
  bool shouldRepaint(covariant _RoutingWirePainter oldDelegate) {
    if (oldDelegate.layout != layout) return true;
    if (oldDelegate.branchClosed.length != branchClosed.length) return true;
    for (var i = 0; i < branchClosed.length; i++) {
      if (oldDelegate.branchClosed[i] != branchClosed[i]) return true;
    }
    if (oldDelegate.splitColumns.length != splitColumns.length) return true;
    for (var i = 0; i < splitColumns.length; i++) {
      if (oldDelegate.splitColumns[i] != splitColumns[i]) return true;
    }
    if (oldDelegate.mixerColumns.length != mixerColumns.length) return true;
    for (var i = 0; i < mixerColumns.length; i++) {
      if (oldDelegate.mixerColumns[i] != mixerColumns[i]) return true;
    }
    if (oldDelegate.separateB.length != separateB.length) return true;
    for (var i = 0; i < separateB.length; i++) {
      if (oldDelegate.separateB[i] != separateB[i]) return true;
    }
    return false;
  }
}
