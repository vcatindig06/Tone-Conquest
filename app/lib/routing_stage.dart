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
const double _cardLeft = 7;
const double _cardWidth = ToneControlMetrics.endpointWidth;
const double _cardHeight = ToneControlMetrics.endpointHeight;
const double _wireStartX = 49;
const double _branchVisualSize = 18;

/// Two coordinate sets for the routing canvas. The regular set matches the
/// reference image. The compact set tightens vertical gaps and enlarges hit
/// targets for short Android landscape screens.
class _StageLayout {
  const _StageLayout({
    required this.width,
    required this.height,
    required this.main0Y,
    required this.branch0Y,
    required this.main1Y,
    required this.branch1Y,
    required this.outputX,
    required this.outputNodeX,
    required this.outputLabelX,
    required this.loopDrop,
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
  final double outputNodeX;
  final double outputLabelX;
  final double loopDrop;
  final List<double> main0Centers;
  final List<double> branch0Centers;
  final List<double> main1Centers;
  final List<double> branch1Centers;
  final double branchHitSize;
  final bool isCompact;

  double get topBarTop => isCompact ? 4 : 7;
  double get topBarWidth => width - _topBarLeft * 2;
  double get topBarHeight => isCompact ? 48 : 38;
  double get outputLabelWidth => width - outputLabelX;
  double get split0X => (main0Centers[3] + main0Centers[4]) / 2;
  double get split1X => (main1Centers[3] + main1Centers[4]) / 2;
  double get branchHitLeft => width - branchHitSize;

  static const regular = _StageLayout(
    width: 950,
    height: 420,
    main0Y: 70,
    branch0Y: 160,
    main1Y: 250,
    branch1Y: 340,
    outputX: 870,
    outputNodeX: 890,
    outputLabelX: 900,
    loopDrop: 28,
    main0Centers: [120, 210, 300, 390, 480, 570, 660, 750],
    branch0Centers: [509, 560, 611, 662, 713, 764, 815, 866],
    main1Centers: [120, 210, 300, 390, 480, 570, 660, 750],
    branch1Centers: [509, 560, 611, 662, 713, 764, 815, 866],
    branchHitSize: ToneControlMetrics.minTapTarget,
    isCompact: false,
  );

  static const compact = _StageLayout(
    width: 820,
    height: 360,
    main0Y: 82,
    branch0Y: 162,
    main1Y: 242,
    branch1Y: 322,
    outputX: 750,
    outputNodeX: 770,
    outputLabelX: 780,
    loopDrop: 34,
    main0Centers: [90, 165, 240, 315, 390, 465, 540, 615],
    branch0Centers: [427, 472.5, 518, 563.5, 609, 654.5, 700, 745.5],
    main1Centers: [90, 165, 240, 315, 390, 465, 540, 615],
    branch1Centers: [427, 472.5, 518, 563.5, 609, 654.5, 700, 745.5],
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
    required this.selectedBank,
    required this.showAllBanks,
    required this.triggerKey,
    required this.branchClosed,
    this.separateB = const [false, false],
    this.onMixerLongPress,
    required this.onSlotTap,
    required this.onEmptySlotTap,
    required this.onInputTap,
    required this.onBranchAddTap,
    required this.onOutputTap,
    required this.onAddTap,
    required this.onToggleBranch,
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
  final int? selectedInput;
  final String activeCode;
  final String activeName;
  final String selectedBank;
  final bool showAllBanks;
  final GlobalKey triggerKey;
  final List<bool> branchClosed;
  final List<bool> separateB;
  final ValueChanged<int>? onMixerLongPress;
  final ValueChanged<int> onSlotTap;
  final ValueChanged<int> onEmptySlotTap;
  final ValueChanged<int> onInputTap;
  final ValueChanged<int> onBranchAddTap;
  final ValueChanged<int> onOutputTap;
  final VoidCallback onAddTap;
  final ValueChanged<int> onToggleBranch;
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
    var splitColumn = 3;
    var dragColumn = 3.0;
    return StatefulBuilder(
      builder: (context, setState) {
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
          final splitX = (layout.main0Centers[splitColumn.clamp(0, 6)] +
                  layout.main0Centers[splitColumn.clamp(0, 6) + 1]) /
              2;
          return Padding(
            padding: EdgeInsets.all(layout.isCompact ? ToneSpacing.xxs : ToneSpacing.xs),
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
                        selectedBank: selectedBank,
                        showAllBanks: showAllBanks,
                        litSwitches: litSwitches,
                        allBanksLabel: allBanksLabel,
                        allBanksSubLabel: allBanksSubLabel,
                        triggerKey: triggerKey,
                        onPresetTap: onPresetTap,
                        onSave: onSave,
                        onAddTap: onAddTap,
                        onPrevious: onPrevious,
                        onNext: onNext,
                        onBankSelected: onBankSelected,
                        onAllBanks: onAllBanks,
                        onMenuAction: onMenuAction,
                      ),
                    ),
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          key: const ValueKey('routing-wires'),
                          painter: _RoutingWirePainter(
                            layout: layout,
                            branchClosed: branchClosed,
                            separateB: separateB,
                            splitX: splitX,
                          ),
                        ),
                      ),
                    ),
                    _laneCard(
                      'In',
                      '1',
                      layout.main0Y,
                      inputIndex: 0,
                      selected: selectedInput == 0,
                      onTap: () => onInputTap(0),
                    ),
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
                        tileSize: ToneControlMetrics.minTapTarget,
                      ),
                    _outputLabel(0, layout.main0Y, layout),
                    _inlineAdd(0, layout.branch0Y, layout),
                    _removeBranchButton(0, layout.branch0Y, layout),
                    Positioned(
                      left: splitX - 10,
                      top: layout.main0Y - 10,
                      child: GestureDetector(
                        key: const ValueKey('rig-split-handle'),
                        onHorizontalDragStart: (_) {
                          dragColumn = splitColumn.toDouble();
                        },
                        onHorizontalDragUpdate: (details) {
                          dragColumn += details.delta.dx /
                              (layout.main0Centers[1] - layout.main0Centers[0]);
                          final next = dragColumn.round().clamp(0, 6);
                          if (next != splitColumn) {
                            setState(() => splitColumn = next);
                          }
                        },
                        onTap: () => setState(
                          () => splitColumn = (splitColumn + 1).clamp(0, 6),
                        ),
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: const Color(0xFF4DD0E1).withValues(alpha: 0.85),
                            shape: BoxShape.circle,
                            border: Border.all(color: const Color(0xFF071018)),
                          ),
                          child: const Center(
                            child: Text(
                              'S',
                              style: TextStyle(
                                color: Color(0xFF071018),
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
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
      },
    );
  }

  Widget _laneCard(
    String topLabel,
    String bottomLabel,
    double centerY, {
    required int inputIndex,
    required VoidCallback onTap,
    bool selected = false,
  }) {
    return Positioned(
      left: _cardLeft,
      top: centerY - _cardHeight / 2,
      width: _cardWidth,
      height: _cardHeight,
      child: Material(
        color: _stageCard,
        borderRadius: BorderRadius.circular(ToneRadii.tile),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('rig-input-$inputIndex'),
          onTap: onTap,
          child: Container(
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
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(topLabel, style: const TextStyle(
                  color: Color(0xFFD4D4D4),
                  fontSize: ToneTypeScale.caption,
                  fontWeight: FontWeight.w600,
                )),
                Text(bottomLabel, style: const TextStyle(
                  color: Color(0xFFF2F2F2),
                  fontSize: ToneTypeScale.label,
                  fontWeight: FontWeight.w800,
                  height: 1.08,
                )),
              ],
            ),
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

  Widget _outputLabel(int group, double centerY, _StageLayout layout) {
    final output = outputs[group];
    return Positioned(
      left: layout.outputLabelX,
      top: centerY - 18,
      width: layout.outputLabelWidth,
      height: 36,
      child: Tooltip(
        message: 'Select ${output.label} routing',
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: ValueKey('rig-output-$group'),
            borderRadius: BorderRadius.circular(ToneRadii.compact),
            onTap: () => onOutputTap(group),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: ToneSpacing.xxs),
                decoration: BoxDecoration(
                  color: output.selected
                      ? _stageAccent.withValues(alpha: 0.16)
                      : const Color(0xFF172433),
                  borderRadius: BorderRadius.circular(ToneRadii.compact),
                  border: Border.all(
                    color: output.selected
                        ? _stageAccent
                        : const Color(0x30FFFFFF),
                  ),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    output.label,
                    style: TextStyle(
                      color: output.selected
                          ? _stageAccent
                          : const Color(0xFFF2F2F2),
                      fontSize: ToneTypeScale.caption,
                      fontWeight: FontWeight.w800,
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

  Widget _inlineAdd(int group, double centerY, _StageLayout layout) {
    final splitX = group == 0 ? layout.split0X : layout.split1X;
    return Positioned(
      left: splitX,
      top: centerY - _blockSize / 2,
      child: _AddTile(
        key: ValueKey('rig-add-branch-$group'),
        onTap: () => onBranchAddTap(group),
        tooltip: 'Add an effect to this branch',
      ),
    );
  }

  Widget _removeBranchButton(int group, double centerY, _StageLayout layout) {
    return Positioned(
      left: layout.branchHitLeft,
      top: centerY - _blockSize / 2 - layout.branchHitSize / 2,
      child: _BranchToggleButton(
        key: ValueKey('rig-toggle-branch-$group'),
        closed: branchClosed[group],
        hitSize: layout.branchHitSize,
        onTap: () => onToggleBranch(group),
        onLongPress: onMixerLongPress == null
            ? null
            : () => onMixerLongPress!(group),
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
    required this.onAddTap,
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
  final VoidCallback onAddTap;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final ValueChanged<String> onBankSelected;
  final VoidCallback onAllBanks;
  final ValueChanged<String> onMenuAction;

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
          Material(
            color: _stageAccent.withValues(alpha: 0.13),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(ToneRadii.small),
              side: BorderSide(color: _stageAccent.withValues(alpha: 0.34)),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: const ValueKey('rig-add-effect-button'),
              onTap: onAddTap,
              child: SizedBox(
                width: compact ? 36 : 30,
                height: barHeight,
                child: Icon(
                  Icons.add_rounded,
                  color: _stageAccent,
                  size: compact ? 23 : 20,
                ),
              ),
            ),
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
      return _AddTile(
        onTap: widget.onTap,
        tooltip: 'Add an effect',
        size: widget.size,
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

    return MouseRegion(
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
                      alignment: Alignment(0, isCabinet ? 0.06 : -0.08),
                      child: value.output
                          ? _FadersIcon(
                              color: iconColor,
                              size: widget.size * (isCabinet ? 0.39 : 0.43),
                            )
                          : Icon(
                              value.icon,
                              color: iconColor,
                              size: widget.size * (isCabinet ? 0.39 : 0.43),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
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
    super.key,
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

class _BranchToggleButton extends StatelessWidget {
  const _BranchToggleButton({
    super.key,
    required this.closed,
    required this.hitSize,
    required this.onTap,
    this.onLongPress,
  });

  final bool closed;
  final double hitSize;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: closed ? 'Create parallel split path' : 'Close parallel split path',
      child: SizedBox(
        width: hitSize,
        height: hitSize,
        child: Center(
          child: Material(
            color: closed ? _stageAccent : const Color(0xFFC9C9C9),
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              onLongPress: onLongPress,
              child: SizedBox(
                width: _branchVisualSize,
                height: _branchVisualSize,
                child: Icon(
                  closed ? Icons.add_rounded : Icons.close_rounded,
                  size: _branchVisualSize * 0.72,
                  color: const Color(0xFF1A1A1A),
                ),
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

class _RoutingWirePainter extends CustomPainter {
  const _RoutingWirePainter({
    required this.layout,
    required this.branchClosed,
    required this.separateB,
    required this.splitX,
  });

  final _StageLayout layout;
  final List<bool> branchClosed;
  final List<bool> separateB;
  final double splitX;

  bool _isSeparate(int index) =>
      index < separateB.length && separateB[index];

  bool _isClosed(int index) =>
      index < branchClosed.length && branchClosed[index];

  Paint _wirePaint(Color color) {
    return Paint()
      ..color = color
      ..strokeWidth = 1.9
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final wire = _wirePaint(_stageWire);
    final closedWire = _wirePaint(const Color(0xFF334253));
    final node = Paint()
      ..color = const Color(0xFFE8D994)
      ..style = PaintingStyle.fill;
    _drawPathGroup(
      canvas,
      wire,
      closedWire,
      node,
      mainY: layout.main0Y,
      branchY: layout.branch0Y,
      splitX: splitX,
      closed: _isClosed(0),
      separate: _isSeparate(0),
    );
  }

  void _drawPathGroup(
    Canvas canvas,
    Paint wire,
    Paint closedWire,
    Paint node, {
    required double mainY,
    required double branchY,
    required double splitX,
    required bool closed,
    required bool separate,
  }) {
    // Main path and parallel branch use independent, state-aware lanes.
    canvas.drawLine(
      Offset(_wireStartX, mainY),
      Offset(layout.outputLabelX, mainY),
      wire,
    );
    // A branch starts at the post-column-4 split and ends at its merge node.
    // It never appears as an independent input lane before the split.
    canvas.drawLine(
      Offset(splitX, branchY),
      Offset(separate ? layout.outputLabelX : layout.outputNodeX, branchY),
      closed ? closedWire : wire,
    );

    // Default lanes remain straight and disconnected. When a split is opened,
    // use Quad Cortex-style orthogonal (right-angle) split and merge legs.
    if (!closed) {
      canvas.drawLine(
        Offset(splitX, mainY + 6),
        Offset(splitX, branchY),
        wire,
      );
      if (! separate)
        canvas.drawLine(
          Offset(layout.outputNodeX, branchY),
          Offset(layout.outputNodeX, mainY - 6),
          wire,
        );

      void drawNode(String label, double x, double y) {
        canvas.drawCircle(Offset(x, y), 6, node);
        final text = TextPainter(
          text: TextSpan(
            text: label,
            style: const TextStyle(
              color: Color(0xFF071018),
              fontSize: ToneTypeScale.compact,
              fontWeight: FontWeight.w900,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        text.paint(
          canvas,
          Offset(x - text.width / 2, y - text.height / 2),
        );
      }

      drawNode('S', splitX, mainY);
      drawNode('M', layout.outputNodeX, mainY);
    }
  }

  @override
  bool shouldRepaint(covariant _RoutingWirePainter oldDelegate) {
    if (oldDelegate.splitX != splitX) return true;
    if (oldDelegate.layout != layout) return true;
    if (oldDelegate.branchClosed.length != branchClosed.length) return true;
    for (var i = 0; i < branchClosed.length; i++) {
      if (oldDelegate.branchClosed[i] != branchClosed[i]) return true;
    }
    if (oldDelegate.separateB.length != separateB.length) return true;
    for (var i = 0; i < separateB.length; i++) {
      if (oldDelegate.separateB[i] != separateB[i]) return true;
    }
    return false;
  }
}
