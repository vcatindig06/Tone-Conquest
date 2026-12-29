import 'brand.dart';

import 'package:flutter/material.dart';

const Color _stageBg = Color(0xFF080E17);
const Color _stageBar = Color(0xFF121D2A);
const Color _stageCard = Color(0xFF172433);
const Color _stageWire = Color(0xFF718296);
const Color _stageAccent = Color(0xFFF07832);
const Color _stageLit = Color(0xFF58B7A7);

const double _blockSize = ToneControlMetrics.fxBlockSize;
const double _topBarLeft = 6;
const double _cardWidth = 46;
const double _cardHeight = ToneControlMetrics.endpointHeight;

/// Two balanced coordinate sets for the routing canvas. Both rows use the
/// same eight column centres so row A and row B line up exactly. The compact
/// set tightens the canvas and controls for short Android landscape screens.
class _StageLayout {
  const _StageLayout({
    required this.width,
    required this.height,
    required this.tileSize,
    required this.main0Y,
    required this.branch0Y,
    required this.outputLabelX,
    required this.columnCenters,
    required this.isCompact,
  });

  final double width;
  final double height;
  final double tileSize;
  final double main0Y;
  final double branch0Y;
  final double outputLabelX;
  final List<double> columnCenters;
  final bool isCompact;

  double get pitch => columnCenters[1] - columnCenters[0];
  double get topBarTop => isCompact ? 4 : 8;
  double get topBarWidth => width - _topBarLeft * 2;
  double get topBarHeight => isCompact ? 44 : 40;
  double get outputLabelWidth => width - outputLabelX - 12;
  double get _firstTileLeft => columnCenters.first - tileSize / 2;
  double get _lastTileRight => columnCenters.last + tileSize / 2;

  /// Same gap between IN and the first FX tile as between the last FX tile
  /// and OUT, so both signal chain lines have equal length.
  double get edgeGap => outputLabelX - _lastTileRight;
  double get inputCardLeft => _firstTileLeft - edgeGap - _cardWidth;
  double get wireStartX => inputCardLeft + _cardWidth;
  double boundaryX(int column) {
    final index = column.clamp(0, columnCenters.length).toInt();
    if (index <= 0) return columnCenters.first - pitch / 2;
    if (index >= columnCenters.length) return columnCenters.last + pitch / 2;
    return (columnCenters[index - 1] + columnCenters[index]) / 2;
  }

  static const regular = _StageLayout(
    width: 1000,
    height: 288,
    tileSize: 68,
    main0Y: 120,
    branch0Y: 210,
    outputLabelX: 906,
    columnCenters: [171, 265, 359, 453, 547, 641, 735, 829],
    isCompact: false,
  );

  static const compact = _StageLayout(
    width: 760,
    height: 224,
    tileSize: 62,
    main0Y: 104,
    branch0Y: 178,
    outputLabelX: 706,
    columnCenters: [150, 222, 294, 366, 438, 510, 582, 654],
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
    this.art,
    this.output = false,
  });

  final String id;
  final String label;
  final Color color;
  final bool enabled;
  final bool selected;
  final IconData? icon;
  final Widget? art;
  final bool output;
}

/// The routing canvas from the reference design: a preset bar, two path
/// groups, coloured icon-only blocks, and left-to-right signal wires.
class RoutingStage extends StatelessWidget {
  const RoutingStage({
    super.key,
    required this.chain,
    required this.outputs,
    required this.selectedSlot,
    this.selectedInput,
    required this.activeCode,
    required this.activeName,
    this.edited = false,
    required this.selectedBank,
    required this.showAllBanks,
    required this.triggerKey,
    this.separateB = const [false, false],
    required this.splitColumn,
    required this.mixColumn,
    required this.onSplitColumnChanged,
    required this.onMixerColumnChanged,
    required this.onSplitterTap,
    required this.onMixerTap,
    required this.onSlotTap,
    required this.onEmptySlotTap,
    required this.onInputTap,
    required this.onOutputTap,
    required this.onAddTap,
    required this.onPresetTap,
    required this.onSave,
    required this.onPrevious,
    required this.onNext,
    required this.onBankSelected,
    required this.onAllBanks,
    required this.onMenuAction,
    required this.canUndo,
    required this.canRedo,
    required this.onUndo,
    required this.onRedo,
    this.showHistory = true,
    this.onMoveSlot,
    this.litSwitches = const {},
    this.allBanksLabel = 'All',
    this.allBanksSubLabel = 'BANKS',
    this.saveMode = false,
    this.onSaveTargetSelected,
  });

  final List<RoutingStageBlock?> chain;
  final List<RoutingStageBlock> outputs;
  final int? selectedSlot;
  final int? selectedInput;
  final String activeCode;
  final String activeName;
  final bool edited;
  final String selectedBank;
  final bool showAllBanks;
  final GlobalKey triggerKey;
  final List<bool> separateB;
  final int splitColumn;
  final int mixColumn;
  final ValueChanged<int> onSplitColumnChanged;
  final ValueChanged<int> onMixerColumnChanged;
  final VoidCallback onSplitterTap;
  final VoidCallback onMixerTap;
  final ValueChanged<int> onSlotTap;
  final ValueChanged<int> onEmptySlotTap;
  final ValueChanged<int> onInputTap;
  final ValueChanged<int> onOutputTap;
  final VoidCallback onAddTap;
  final VoidCallback onPresetTap;
  final VoidCallback onSave;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final ValueChanged<String> onBankSelected;
  final VoidCallback onAllBanks;
  final ValueChanged<String> onMenuAction;
  final bool canUndo;
  final bool canRedo;
  final VoidCallback onUndo;
  final VoidCallback onRedo;
  final bool showHistory;
  final void Function(int from, int to)? onMoveSlot;
  final Set<String> litSwitches;
  final String allBanksLabel;
  final String allBanksSubLabel;
  final bool saveMode;
  final ValueChanged<String>? onSaveTargetSelected;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: _stageBg,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0B1420), Color(0xFF070C13)],
        ),
        border: Border.all(color: const Color(0x20FFFFFF)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final useCompact =
              constraints.maxHeight < 420 ||
              (constraints.maxHeight < 560 && constraints.maxWidth < 830);
          final layout = useCompact
              ? _StageLayout.compact
              : _StageLayout.regular;
          final splitBoundary = splitColumn.clamp(0, 7).toInt();
          final mixBoundary = mixColumn.clamp(1, 8).toInt();
          final splitX = layout.boundaryX(splitBoundary);
          final mixX = layout.boundaryX(mixBoundary);
          final hasMainBlocks = chain.take(8).any((block) => block != null);
          final hasBranchBlocks =
              chain.skip(8).take(8).any((block) => block != null);
          return Padding(
            padding: EdgeInsets.all(layout.isCompact ? ToneSpacing.xxs : ToneSpacing.xs),
            child: Center(
              child: FittedBox(
                fit: BoxFit.contain,
                child: SizedBox(
                  width: layout.width,
                  height: layout.height,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        top: layout.topBarTop,
                        left: _topBarLeft,
                        width: layout.topBarWidth,
                        height: layout.topBarHeight,
                        child: _RoutingTopBar(
                          layout: layout,
                          activeCode: activeCode,
                          activeName: activeName,
                          edited: edited,
                          selectedBank: selectedBank,
                          showAllBanks: showAllBanks,
                          litSwitches: litSwitches,
                          allBanksLabel: allBanksLabel,
                          allBanksSubLabel: allBanksSubLabel,
                          saveMode: saveMode,
                          onSaveTargetSelected: onSaveTargetSelected,
                          triggerKey: triggerKey,
                          onPresetTap: onPresetTap,
                          onSave: onSave,
                          onAddTap: onAddTap,
                          onPrevious: onPrevious,
                          onNext: onNext,
                          onBankSelected: onBankSelected,
                          onAllBanks: onAllBanks,
                          onMenuAction: onMenuAction,
                          canUndo: canUndo,
                          canRedo: canRedo,
                          onUndo: onUndo,
                          onRedo: onRedo,
                          showHistory: showHistory,
                        ),
                      ),
                      Positioned.fill(
                        child: IgnorePointer(
                          child: CustomPaint(
                            key: const ValueKey('routing-wires'),
                            painter: _RoutingWirePainter(
                              layout: layout,
                              splitX: splitX,
                              mixX: mixX,
                              separateB: separateB,
                              hasMainBlocks: hasMainBlocks,
                              hasBranchBlocks: hasBranchBlocks,
                            ),
                          ),
                        ),
                      ),
                      if (hasBranchBlocks)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: CustomPaint(
                              key: const ValueKey('routing-wires-branch'),
                              painter: _RoutingBranchWirePainter(
                                layout: layout,
                                splitX: splitX,
                                mixX: mixX,
                                separateB: separateB,
                              ),
                            ),
                          ),
                        ),
                      _laneCard(
                        0,
                        layout.main0Y,
                        layout: layout,
                        selected: selectedInput == 0,
                        onTap: () => onInputTap(0),
                      ),
                      for (var i = 0; i < 8; i++)
                        _blockAt(
                          slot: i,
                          centerX: layout.columnCenters[i],
                          centerY: layout.main0Y,
                          rowOffset: 0,
                          index: i,
                          tileSize: layout.tileSize,
                        ),
                      for (var i = 0; i < 8; i++)
                        _blockAt(
                          slot: 8 + i,
                          centerX: layout.columnCenters[i],
                          centerY: layout.branch0Y,
                          rowOffset: 8,
                          index: i,
                          tileSize: layout.tileSize,
                        ),
                      _outputLabel(0, layout.main0Y, layout),
                      _MovableRoutingNode(
                        key: const ValueKey('rig-splitter-node'),
                        label: 'S',
                        tooltip: 'Splitter settings · drag to move',
                        centerX: splitX,
                        centerY: layout.main0Y,
                        color: const Color(0xFF4DD0E1),
                        column: splitBoundary,
                        minColumn: 0,
                        maxColumn: mixBoundary - 1,
                        pitch: layout.pitch,
                        onChanged: onSplitColumnChanged,
                        onTap: onSplitterTap,
                      ),
                      if (hasBranchBlocks) ...[
                        _pathLabel(
                          key: const ValueKey('splitter-label-a'),
                          text: 'A (dry)',
                          centerX: splitX,
                          centerY: layout.main0Y - 40,
                          color: const Color(0xFFD6E2EE),
                        ),
                        _pathLabel(
                          key: const ValueKey('splitter-label-b'),
                          text: 'B (wet)',
                          centerX: splitX,
                          centerY: _branchLabelY(layout),
                          color: const Color(0xFF8FE2D9),
                        ),
                        _pathLabel(
                          key: const ValueKey('mixer-label-a'),
                          text: 'A (dry)',
                          centerX: mixX,
                          centerY: layout.main0Y - 40,
                          color: const Color(0xFFD6E2EE),
                        ),
                        if (!(separateB.isNotEmpty && separateB[0]))
                          _pathLabel(
                            key: const ValueKey('mixer-label-b'),
                            text: 'B (wet)',
                            centerX: mixX,
                            centerY: _branchLabelY(layout),
                            color: const Color(0xFF8FE2D9),
                          ),
                      ],
                      _MovableRoutingNode(
                        key: const ValueKey('rig-mixer-node'),
                        label: 'M',
                        tooltip: 'Mixer settings · drag to move',
                        centerX: mixX,
                        centerY: layout.main0Y,
                        color: const Color(0xFFF07832),
                        column: mixBoundary,
                        minColumn: splitBoundary + 1,
                        maxColumn: 8,
                        pitch: layout.pitch,
                        onChanged: onMixerColumnChanged,
                        onTap: onMixerTap,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _endpointCard({
    required String label,
    required Key key,
    required String tooltip,
    required VoidCallback onTap,
    bool selected = false,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: _stageCard,
        borderRadius: BorderRadius.circular(ToneRadii.tile),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: key,
          onTap: onTap,
          child: Container(
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: ToneSpacing.xxs),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF1B2A39), Color(0xFF121E2B)],
              ),
              borderRadius: BorderRadius.circular(ToneRadii.tile),
              border: Border.all(
                color: selected ? _stageAccent : const Color(0x24FFFFFF),
                width: selected ? 1.6 : 1,
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: const TextStyle(
                  color: Color(0xFFF2F2F2),
                  fontSize: ToneTypeScale.caption,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _laneCard(
    int inputIndex,
    double centerY, {
    required _StageLayout layout,
    required VoidCallback onTap,
    bool selected = false,
  }) {
    return Positioned(
      left: layout.inputCardLeft,
      top: centerY - _cardHeight / 2,
      width: _cardWidth,
      height: _cardHeight,
      child: _endpointCard(
        label: 'IN',
        key: ValueKey('rig-input-$inputIndex'),
        tooltip: 'Select IN routing',
        selected: selected,
        onTap: onTap,
      ),
    );
  }

  Widget _blockAt({
    required int slot,
    required double centerX,
    required double centerY,
    required int rowOffset,
    required int index,
    double tileSize = _blockSize,
  }) {
    final block = chain[slot];
    final tile = _SignalBlockTile(
      key: ValueKey('rig-block-${block?.id ?? 'empty'}-$rowOffset-$index'),
      block: block,
      onTap: block == null
          ? () => onEmptySlotTap(slot)
          : () => onSlotTap(slot),
      size: tileSize,
    );
    final canMove = onMoveSlot != null;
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
                  child: Transform.scale(
                    scale: 1.08,
                    child: _SignalBlockTile(
                      key: const ValueKey('rig-drag-feedback'),
                      block: RoutingStageBlock(
                        id: block.id,
                        label: block.label,
                        color: block.color,
                        enabled: block.enabled,
                        selected: true,
                        icon: block.icon,
                        art: block.art,
                        output: block.output,
                      ),
                      onTap: () {},
                      size: tileSize,
                    ),
                  ),
                ),
                childWhenDragging: Opacity(opacity: 0.25, child: tile),
                child: tile,
              )
            : tile;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            MouseRegion(
              cursor: block == null
                  ? SystemMouseCursors.click
                  : canMove
                      ? SystemMouseCursors.grab
                      : SystemMouseCursors.click,
              child: moving,
            ),
            if (candidates.isNotEmpty)
              Positioned(
                left: -5,
                top: -5,
                right: -5,
                bottom: -5,
                child: IgnorePointer(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    decoration: BoxDecoration(
                      color: _stageAccent.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(ToneRadii.panel),
                      border: Border.all(color: _stageAccent, width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: _stageAccent.withValues(alpha: 0.35),
                          blurRadius: 14,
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
      left: centerX - tileSize / 2,
      top: centerY - tileSize / 2,
      child: child,
    );
  }

  /// Sits in the gap between the main row and the branch row, clear of both
  /// rows' tiles and of the splitter/mixer drag area.
  static double _branchLabelY(_StageLayout layout) =>
      (layout.main0Y + 25 + layout.branch0Y - layout.tileSize / 2) / 2;

  Widget _pathLabel({
    required Key key,
    required String text,
    required double centerX,
    required double centerY,
    required Color color,
  }) {
    return Positioned(
      left: centerX - 34,
      top: centerY - 7,
      width: 68,
      height: 14,
      child: IgnorePointer(
        child: Center(
          child: Container(
            key: key,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              color: const Color(0xFF0B1420).withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: color.withValues(alpha: 0.45),
                width: 0.8,
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                text,
                maxLines: 1,
                style: TextStyle(
                  color: color,
                  fontSize: 8.5,
                  fontWeight: FontWeight.w800,
                  height: 1.0,
                  letterSpacing: 0.2,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _outputLabel(int group, double centerY, _StageLayout layout) {
    final output = outputs[group];
    return Positioned(
      left: layout.outputLabelX,
      top: centerY - _cardHeight / 2,
      width: _cardWidth,
      height: _cardHeight,
      child: _endpointCard(
        label: 'OUT',
        key: ValueKey('rig-output-$group'),
        tooltip: 'Select ${output.label} routing',
        selected: output.selected,
        onTap: () => onOutputTap(group),
      ),
    );
  }
}

/// A draggable S/M node that snaps to column boundaries. Tapping opens the
/// matching parameter dialog; horizontal dragging moves the split or merge.
class _MovableRoutingNode extends StatefulWidget {
  const _MovableRoutingNode({
    super.key,
    required this.label,
    required this.tooltip,
    required this.centerX,
    required this.centerY,
    required this.color,
    required this.column,
    required this.minColumn,
    required this.maxColumn,
    required this.pitch,
    required this.onChanged,
    required this.onTap,
  });

  final String label;
  final String tooltip;
  final double centerX;
  final double centerY;
  final Color color;
  final int column;
  final int minColumn;
  final int maxColumn;
  final double pitch;
  final ValueChanged<int> onChanged;
  final VoidCallback onTap;

  @override
  State<_MovableRoutingNode> createState() => _MovableRoutingNodeState();
}

class _MovableRoutingNodeState extends State<_MovableRoutingNode> {
  double? _dragColumn;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: widget.centerX - 25,
      top: widget.centerY - 25,
      child: Tooltip(
        message: widget.tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onHorizontalDragStart: (_) =>
              _dragColumn = widget.column.toDouble(),
          onHorizontalDragUpdate: (details) {
            final pitch = widget.pitch <= 0 ? 1.0 : widget.pitch;
            _dragColumn = (_dragColumn ?? widget.column.toDouble()) +
                details.delta.dx / pitch;
            final next = _dragColumn!
                .round()
                .clamp(widget.minColumn, widget.maxColumn)
                .toInt();
            if (next != widget.column) widget.onChanged(next);
          },
          onHorizontalDragEnd: (_) => _dragColumn = null,
          onHorizontalDragCancel: () => _dragColumn = null,
          child: SizedBox(
            width: 50,
            height: 50,
            child: Center(
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: widget.color,
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFF071018), width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: widget.color.withValues(alpha: 0.35),
                      blurRadius: 8,
                    ),
                  ],
                ),
                child: Center(
                  child: Text(
                    widget.label,
                    style: const TextStyle(
                      color: Color(0xFF071018),
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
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
    required this.edited,
    required this.selectedBank,
    required this.showAllBanks,
    required this.litSwitches,
    required this.allBanksLabel,
    required this.allBanksSubLabel,
    required this.triggerKey,
    required this.onPresetTap,
    required this.onSave,
    required this.onAddTap,
    required this.onPrevious,
    required this.onNext,
    required this.onBankSelected,
    required this.onAllBanks,
    required this.onMenuAction,
    required this.canUndo,
    required this.canRedo,
    required this.onUndo,
    required this.onRedo,
    required this.showHistory,
    this.saveMode = false,
    this.onSaveTargetSelected,
  });

  final _StageLayout layout;
  final String activeCode;
  final String activeName;
  final bool edited;
  final String selectedBank;
  final bool showAllBanks;
  final Set<String> litSwitches;
  final String allBanksLabel;
  final String allBanksSubLabel;
  final bool saveMode;
  final ValueChanged<String>? onSaveTargetSelected;
  final GlobalKey triggerKey;
  final VoidCallback onPresetTap;
  final VoidCallback onSave;
  final VoidCallback onAddTap;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final ValueChanged<String> onBankSelected;
  final VoidCallback onAllBanks;
  final ValueChanged<String> onMenuAction;
  final bool canUndo;
  final bool canRedo;
  final VoidCallback onUndo;
  final VoidCallback onRedo;
  final bool showHistory;

  @override
  Widget build(BuildContext context) {
    final compact = layout.isCompact;
    final barHeight = layout.topBarHeight;
    final stepWidth = compact ? 40.0 : 31.0;
    final saveWidth = compact ? 38.0 : 30.0;
    final menuWidth = compact ? 32.0 : 27.0;
    final bankWidth = compact ? 26.0 : 25.0;
    final bankHeight = compact ? 40.0 : 30.0;
    final allWidth = compact ? 28.0 : 31.0;
    final allHeight = compact ? 40.0 : 31.0;
    return Material(
      color: _stageBar,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ToneRadii.control),
        side: const BorderSide(color: Color(0x24FFFFFF)),
      ),
      elevation: 2,
      shadowColor: Colors.black.withValues(alpha: 0.32),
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
            margin: const EdgeInsets.symmetric(horizontal: ToneSpacing.xxs),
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
                    padding: const EdgeInsets.symmetric(horizontal: ToneSpacing.tight),
                    child: Row(
                      children: [
                        Text(
                          activeCode,
                          style: const TextStyle(
                            color: Color(0xFFAAB4BF),
                            fontSize: ToneTypeScale.captionEmphasis,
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
                              fontSize: ToneTypeScale.titleSmall,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.1,
                            ),
                          ),
                        ),
                        if (edited)
                          Padding(
                            padding: const EdgeInsets.only(left: ToneSpacing.xxs),
                            child: Tooltip(
                              message: 'Unsaved changes',
                              child: Container(
                                key: const ValueKey('preset-edited-marker'),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: _stageAccent.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(
                                    color: _stageAccent.withValues(alpha: 0.55),
                                    width: 0.8,
                                  ),
                                ),
                                child: const Text(
                                  'Edited',
                                  style: TextStyle(
                                    color: Color(0xFFFFC08A),
                                    fontSize: 9,
                                    fontWeight: FontWeight.w800,
                                    height: 1.0,
                                  ),
                                ),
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
          const SizedBox(width: ToneSpacing.micro),
          SizedBox(
            width: menuWidth,
            height: barHeight,
            child: PopupMenuButton<String>(
              tooltip: 'Preset options',
              padding: EdgeInsets.zero,
              position: PopupMenuPosition.under,
              color: const Color(0xFF1B1B1B),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(ToneRadii.control),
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
                  child: Text('Add preset', style: TextStyle(fontSize: ToneTypeScale.bodySmall)),
                ),
                PopupMenuItem<String>(
                  key: ValueKey('preset-menu-delete'),
                  value: 'delete',
                  height: 38,
                  child: Text('Delete current preset', style: TextStyle(fontSize: ToneTypeScale.bodySmall)),
                ),
                PopupMenuItem<String>(
                  value: 'rename',
                  height: 38,
                  child: Text('Rename preset', style: TextStyle(fontSize: ToneTypeScale.bodySmall)),
                ),
                PopupMenuItem<String>(
                  value: 'refresh',
                  height: 38,
                  child: Text(
                    'Refresh presets',
                    style: TextStyle(fontSize: ToneTypeScale.bodySmall),
                  ),
                ),
              ],
            ),
          ),
          if (showHistory) ...[
            const SizedBox(width: 3),
            _TopIconButton(
              key: const ValueKey('rig-undo'),
              icon: Icons.undo_rounded,
              tooltip: 'Undo rig change',
              onTap: canUndo ? onUndo : null,
              width: compact ? 33 : 28,
              height: barHeight,
              iconSize: compact ? 18 : 17,
            ),
            _TopIconButton(
              key: const ValueKey('rig-redo'),
              icon: Icons.redo_rounded,
              tooltip: 'Redo rig change',
              onTap: canRedo ? onRedo : null,
              width: compact ? 33 : 28,
              height: barHeight,
              iconSize: compact ? 18 : 17,
            ),
          ],
          SizedBox(width: compact ? 5 : 7),
          for (final letter in _bankLetters)
            _bankButton(letter, bankWidth, bankHeight, compact),
          Container(
            width: 1,
            height: compact ? 24 : 18,
            color: const Color(0x1FFFFFFF),
            margin: const EdgeInsets.only(left: ToneSpacing.fine, right: ToneSpacing.tight),
          ),
          Material(
            color: showAllBanks ? const Color(0xFF2B2B2B) : Colors.transparent,
            borderRadius: BorderRadius.circular(ToneRadii.tiny),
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
                            fontSize: ToneTypeScale.caption,
                            fontWeight: FontWeight.w700,
                            height: 1.0,
                          ),
                        ),
                        const SizedBox(height: ToneSpacing.nano),
                        Text(
                          allBanksSubLabel,
                          style: const TextStyle(
                            color: Color(0xFF8F8F8F),
                            fontSize: ToneTypeScale.caption,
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
          const SizedBox(width: ToneSpacing.micro),
          SizedBox(
            width: compact ? 28 : 26,
            height: allHeight,
            child: PopupMenuButton<String>(
              key: const ValueKey('preset-save-target-button'),
              tooltip: 'Save to bank, scene, or stomp',
              padding: EdgeInsets.zero,
              position: PopupMenuPosition.under,
              color: const Color(0xFF1B1B1B),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(ToneRadii.control),
              ),
              icon: Icon(
                Icons.save_alt_rounded,
                color: const Color(0xFFBDBDBD),
                size: compact ? 18 : 17,
              ),
              onSelected: (value) => onSaveTargetSelected?.call(value),
              itemBuilder: (context) => const [
                PopupMenuItem<String>(
                  key: ValueKey('save-to-bank'),
                  value: 'bank',
                  height: 38,
                  child: Text('Save to Bank', style: TextStyle(fontSize: ToneTypeScale.bodySmall)),
                ),
                PopupMenuItem<String>(
                  key: ValueKey('save-to-scene'),
                  value: 'scene',
                  height: 38,
                  child: Text('Save to Scene', style: TextStyle(fontSize: ToneTypeScale.bodySmall)),
                ),
                PopupMenuItem<String>(
                  key: ValueKey('save-to-stomp'),
                  value: 'stomp',
                  height: 38,
                  child: Text('Save to Stomp', style: TextStyle(fontSize: ToneTypeScale.bodySmall)),
                ),
              ],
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
    final saveGlow = saveMode;
    final background = saveGlow
        ? _stageLit
        : selected
            ? _stageAccent
            : lit
                ? _stageLit
                : const Color(0xFF262626);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: ToneSpacing.hairlinePlus),
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(ToneRadii.tiny),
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
  final VoidCallback? onTap;
  final double width;
  final double height;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: tooltip,
      child: SizedBox(
        width: width,
        height: height,
        child: Tooltip(
          message: tooltip,
          excludeFromSemantics: true,
          child: InkWell(
            onTap: onTap,
            child: Center(
              child: Icon(
                icon,
                size: iconSize,
                color: enabled
                    ? const Color(0xFFBDBDBD)
                    : const Color(0x55BDBDBD),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SignalBlockTile extends StatefulWidget {
  const _SignalBlockTile({
    super.key,
    required this.block,
    required this.onTap,
    this.size = _blockSize,
  });

  final RoutingStageBlock? block;
  final VoidCallback onTap;
  final double size;

  @override
  State<_SignalBlockTile> createState() => _SignalBlockTileState();
}

class _SignalBlockTileState extends State<_SignalBlockTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final value = widget.block;
    if (value == null) {
      return _withLabel(
        _AddTile(
          onTap: widget.onTap,
          tooltip: 'Add an effect',
          size: widget.size,
        ),
        null,
      );
    }

    final color = value.color;
    final highlighted = value.selected || _hovered;
    final border = value.enabled
        ? color.withValues(alpha: highlighted ? 1 : 0.82)
        : color.withValues(alpha: 0.24);
    final fill = Color.lerp(
      const Color(0xFF101923),
      color,
      value.enabled
          ? (value.selected ? 0.25 : _hovered ? 0.19 : 0.12)
          : 0.035,
    )!;
    final iconColor = Colors.white.withValues(
      alpha: value.enabled ? 0.96 : 0.30,
    );
    final id = value.id;
    final isCabinet = id == 'amp' ||
        id.startsWith('amp_') ||
        id == 'nam_amp' ||
        id.startsWith('cab_');
    final hasArt = value.art != null;
    if (hasArt) {
      return _withLabel(MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Tooltip(
          message: value.label,
          waitDuration: const Duration(milliseconds: 420),
          child: AnimatedScale(
            scale: _hovered ? 1.04 : 1,
            duration: const Duration(milliseconds: 130),
            curve: Curves.easeOutCubic,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: widget.onTap,
                borderRadius: BorderRadius.circular(ToneRadii.surface),
                splashColor: color.withValues(alpha: 0.20),
                child: SizedBox(
                  width: widget.size,
                  height: widget.size,
                  child: FittedBox(
                    fit: BoxFit.contain,
                    child: value.enabled
                        ? value.art!
                        : Opacity(opacity: 0.35, child: value.art!),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      value,
      );
    }

    return _withLabel(MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: value.label,
        waitDuration: const Duration(milliseconds: 420),
        child: AnimatedScale(
          scale: _hovered ? 1.045 : 1,
          duration: const Duration(milliseconds: 130),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 130),
            curve: Curves.easeOutCubic,
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(ToneRadii.surface),
              boxShadow: highlighted && value.enabled
                  ? [
                      BoxShadow(
                        color: color.withValues(alpha: value.selected ? 0.34 : 0.22),
                        blurRadius: value.selected ? 15 : 10,
                        spreadRadius: value.selected ? 1 : 0,
                      ),
                    ]
                  : null,
            ),
            child: Material(
              color: fill,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(ToneRadii.surface),
                side: BorderSide(
                  color: border,
                  width: value.selected ? 2.5 : _hovered ? 2 : 1.5,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: widget.onTap,
                hoverColor: color.withValues(alpha: 0.10),
                splashColor: color.withValues(alpha: 0.24),
                child: Stack(
                  children: [
                    if (!hasArt)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: CustomPaint(
                            painter: _PedalTilePainter(
                              color: color,
                              enabled: value.enabled,
                              selected: value.selected,
                              cabinet: isCabinet,
                            ),
                          ),
                        ),
                      ),
                    Align(
                      alignment: hasArt
                          ? Alignment.center
                          : Alignment(0, isCabinet ? 0.06 : -0.08),
                      child: value.output
                          ? _FadersIcon(
                              color: iconColor,
                              size: widget.size * (isCabinet ? 0.39 : 0.43),
                            )
                          : (hasArt
                              ? SizedBox(
                                  width: widget.size * 0.66,
                                  height: widget.size * 0.66,
                                  child: value.art,
                                )
                              : Icon(
                                  value.icon,
                                  color: iconColor,
                                  size: widget.size * (isCabinet ? 0.39 : 0.43),
                                )),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ), value);
  }

  Widget _withLabel(Widget tile, RoutingStageBlock? value) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(width: widget.size, height: widget.size, child: tile),
        const SizedBox(height: 2),
        SizedBox(
          width: widget.size,
          height: 10,
          child: value == null
              ? null
              : FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value.label.toUpperCase(),
                    maxLines: 1,
                    style: TextStyle(
                      color: Colors.white.withValues(
                        alpha: value.enabled ? 0.86 : 0.36,
                      ),
                      fontSize: 8.5,
                      fontWeight: FontWeight.w700,
                      height: 1,
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

/// Paints the reference pedal-board details inside each grid tile: a warm
/// metallic faceplate, status LED, footswitch, or cabinet grille.
class _PedalTilePainter extends CustomPainter {
  const _PedalTilePainter({
    required this.color,
    required this.enabled,
    required this.selected,
    required this.cabinet,
  });

  final Color color;
  final bool enabled;
  final bool selected;
  final bool cabinet;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final accent = enabled ? color : const Color(0xFF4B5B6E);
    final plateHeight = (h * 0.23).clamp(9.0, 14.0).toDouble();

    final plate = RRect.fromRectAndRadius(
      Rect.fromLTWH(2.5, 2.5, w - 5, plateHeight - 2.5),
      const Radius.circular(4),
    );
    canvas.drawRRect(
      plate,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: enabled ? 0.14 : 0.05),
            Colors.white.withValues(alpha: 0.02),
          ],
        ).createShader(plate.outerRect),
    );
    canvas.drawLine(
      Offset(4, plateHeight),
      Offset(w - 4, plateHeight),
      Paint()
        ..color = accent.withValues(alpha: enabled ? 0.62 : 0.22)
        ..strokeWidth = 1.1
        ..strokeCap = StrokeCap.round,
    );

    final screw = Paint()..color = Colors.white.withValues(alpha: enabled ? 0.32 : 0.14);
    canvas.drawCircle(const Offset(6, 6.2), 1.15, screw);
    canvas.drawCircle(Offset(w - 6, 6.2), 1.15, screw);

    if (cabinet) {
      final grille = Rect.fromLTWH(w * 0.18, plateHeight + 3, w * 0.64, h - plateHeight - 8);
      final grilleRRect = RRect.fromRectAndRadius(grille, const Radius.circular(3));
      canvas.drawRRect(
        grilleRRect,
        Paint()..color = const Color(0xFF060B12).withValues(alpha: 0.82),
      );
      canvas.save();
      canvas.clipRRect(grilleRRect);
      final grilleLine = Paint()
        ..color = accent.withValues(alpha: enabled ? 0.25 : 0.10)
        ..strokeWidth = 0.8;
      for (var y = grille.top + 2; y < grille.bottom; y += 3.0) {
        canvas.drawLine(Offset(grille.left, y), Offset(grille.right, y), grilleLine);
      }
      canvas.drawLine(
        Offset(w / 2, grille.top),
        Offset(w / 2, grille.bottom),
        grilleLine,
      );
      canvas.restore();
      canvas.drawRRect(
        grilleRRect,
        Paint()
          ..color = accent.withValues(alpha: enabled ? 0.40 : 0.16)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8,
      );
      canvas.drawLine(
        Offset(w * 0.28, h - 4),
        Offset(w * 0.72, h - 4),
        Paint()
          ..color = accent.withValues(alpha: enabled ? 0.52 : 0.20)
          ..strokeWidth = 1.2
          ..strokeCap = StrokeCap.round,
      );
    } else {
      final switchCenter = Offset(w / 2, h - 8);
      const outerRadius = 4.8;
      canvas.drawCircle(
        switchCenter,
        outerRadius,
        Paint()..color = const Color(0xFF0A121C),
      );
      canvas.drawCircle(
        switchCenter,
        outerRadius,
        Paint()
          ..color = accent.withValues(alpha: enabled ? 0.68 : 0.25)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      );
      canvas.drawCircle(
        switchCenter,
        outerRadius * 0.55,
        Paint()
          ..color = enabled
              ? accent.withValues(alpha: 0.58)
              : const Color(0xFF1A2533),
      );
      canvas.drawCircle(
        switchCenter,
        outerRadius * 0.22,
        Paint()..color = Colors.white.withValues(alpha: enabled ? 0.38 : 0.12),
      );
    }

    final led = Offset(w - 8, 5.6);
    if (enabled) {
      canvas.drawCircle(led, 5.5, Paint()..color = _stageLit.withValues(alpha: 0.22));
      canvas.drawCircle(led, 2.2, Paint()..color = _stageLit);
    } else {
      canvas.drawCircle(led, 2.2, Paint()..color = const Color(0xFF2A3A4A));
    }

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(1, 1, w - 2, h - 2),
        const Radius.circular(8),
      ),
      Paint()
        ..color = Colors.white.withValues(alpha: selected ? 0.16 : 0.05)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8,
    );
  }

  @override
  bool shouldRepaint(covariant _PedalTilePainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.enabled != enabled ||
      oldDelegate.selected != selected ||
      oldDelegate.cabinet != cabinet;
}

class _AddTile extends StatelessWidget {
  const _AddTile({
    required this.onTap,
    required this.tooltip,
    this.size = _blockSize,
  });

  final VoidCallback onTap;
  final String tooltip;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: _stageCard,
        borderRadius: BorderRadius.circular(ToneRadii.tile),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          hoverColor: _stageAccent.withValues(alpha: 0.12),
          splashColor: _stageAccent.withValues(alpha: 0.18),
          child: SizedBox(
            width: size,
            height: size,
            child: Center(
              child: Icon(
                Icons.add_rounded,
                color: const Color(0xFFD6D6D6),
                size: size * 0.5,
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
      canvas.drawCircle(Offset(xs[i], knobY[i]), 2.9, knob);
    }
  }

  @override
  bool shouldRepaint(covariant _FadersPainter oldDelegate) =>
      oldDelegate.color != color;
}

Paint _routingWirePaint(Color color) {
  return Paint()
    ..color = color
    ..strokeWidth = 2.0
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
}

class _RoutingWirePainter extends CustomPainter {
  const _RoutingWirePainter({
    required this.layout,
    required this.separateB,
    required this.splitX,
    required this.mixX,
    required this.hasMainBlocks,
    required this.hasBranchBlocks,
  });

  final _StageLayout layout;
  final List<bool> separateB;
  final double splitX;
  final double mixX;
  final bool hasMainBlocks;
  final bool hasBranchBlocks;

  bool _isSeparate(int index) =>
      index < separateB.length && separateB[index];

  @override
  void paint(Canvas canvas, Size size) {
    // A row only draws a signal line when it has at least one FX block.
    // The main line always continues to the OUT block when the rig is in use.
    if (!hasMainBlocks && !hasBranchBlocks) return;
    final wire = _routingWirePaint(_stageWire);
    final mainY = layout.main0Y;
    if (hasMainBlocks) {
      canvas.drawLine(
        Offset(layout.wireStartX, mainY),
        Offset(layout.outputLabelX, mainY),
        wire,
      );
    } else {
      final separate = _isSeparate(0);
      canvas.drawLine(
        Offset(layout.wireStartX, mainY),
        Offset(splitX, mainY),
        wire,
      );
      if (!separate) {
        canvas.drawLine(
          Offset(mixX, mainY),
          Offset(layout.outputLabelX, mainY),
          wire,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RoutingWirePainter oldDelegate) {
    if (oldDelegate.splitX != splitX) return true;
    if (oldDelegate.mixX != mixX) return true;
    if (oldDelegate.layout != layout) return true;
    if (oldDelegate.hasMainBlocks != hasMainBlocks) return true;
    if (oldDelegate.hasBranchBlocks != hasBranchBlocks) return true;
    if (oldDelegate.separateB.length != separateB.length) return true;
    for (var i = 0; i < separateB.length; i++) {
      if (oldDelegate.separateB[i] != separateB[i]) return true;
    }
    return false;
  }
}

/// Draws the parallel row only while Path B has a placed FX block.
class _RoutingBranchWirePainter extends CustomPainter {
  const _RoutingBranchWirePainter({
    required this.layout,
    required this.separateB,
    required this.splitX,
    required this.mixX,
  });

  final _StageLayout layout;
  final List<bool> separateB;
  final double splitX;
  final double mixX;

  @override
  void paint(Canvas canvas, Size size) {
    final wire = _routingWirePaint(_stageWire);
    final mainY = layout.main0Y;
    final branchY = layout.branch0Y;
    final separate = separateB.isNotEmpty && separateB[0];
    final endX = separate ? layout.outputLabelX : mixX;
    canvas.drawLine(Offset(splitX, mainY), Offset(splitX, branchY), wire);
    canvas.drawLine(Offset(splitX, branchY), Offset(endX, branchY), wire);
    // Both the merged path and the separate path end at the OUT block.
    canvas.drawLine(
      Offset(separate ? endX : mixX, branchY),
      Offset(separate ? endX : mixX, mainY),
      wire,
    );
  }

  @override
  bool shouldRepaint(covariant _RoutingBranchWirePainter oldDelegate) {
    if (oldDelegate.splitX != splitX) return true;
    if (oldDelegate.mixX != mixX) return true;
    if (oldDelegate.layout != layout) return true;
    if (oldDelegate.separateB.length != separateB.length) return true;
    for (var i = 0; i < separateB.length; i++) {
      if (oldDelegate.separateB[i] != separateB[i]) return true;
    }
    return false;
  }
}
