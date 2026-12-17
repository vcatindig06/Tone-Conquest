import 'package:flutter/material.dart';

const Color _stageBg = Color(0xFF030303);
const Color _stageBar = Color(0xFF171717);
const Color _stageCard = Color(0xFF1B1B1B);
const Color _stageWire = Color(0xFFD7D7D7);
const Color _stageAccent = Color(0xFFF4D21C);
const Color _stageLit = Color(0xFF50ACB8);

const double _blockSize = 52;

const double _stageCorner = 9;
const double _topBarLeft = 6;
const double _cardLeft = 7;
const double _cardWidth = 42;
const double _cardHeight = 58;
const double _wireStartX = 49;
const double _leftLoopX = 51;
const double _inlineAddX = 166;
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
  double get topBarHeight => isCompact ? 48 : 34;
  double get outputLabelWidth => width - outputLabelX;
  double get split0X => (main0Centers[3] + main0Centers[4]) / 2;
  double get split1X => (main1Centers[3] + outputX) / 2;
  double get branchHitLeft => outputX + _blockSize / 2 - branchHitSize / 2 - 2;

  static const regular = _StageLayout(
    width: 688,
    height: 387,
    main0Y: 100,
    branch0Y: 192,
    main1Y: 260,
    branch1Y: 352,
    outputX: 604,
    outputNodeX: 637,
    outputLabelX: 646,
    loopDrop: 28,
    main0Centers: [84, 192, 268, 352, 428, 504],
    branch0Centers: [360, 440],
    main1Centers: [84, 216, 432, 504],
    branch1Centers: [350, 406, 462, 518],
    branchHitSize: 40,
    isCompact: false,
  );

  static const compact = _StageLayout(
    width: 620,
    height: 330,
    main0Y: 84,
    branch0Y: 152,
    main1Y: 226,
    branch1Y: 294,
    outputX: 542,
    outputNodeX: 574,
    outputLabelX: 580,
    loopDrop: 34,
    main0Centers: [78, 158, 238, 319, 399, 472],
    branch0Centers: [325, 400],
    main1Centers: [78, 194, 392, 472],
    branch1Centers: [302, 358, 414, 470],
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
    required this.activeCode,
    required this.activeName,
    required this.selectedBank,
    required this.showAllBanks,
    required this.triggerKey,
    required this.branchClosed,
    required this.onSlotTap,
    required this.onEmptySlotTap,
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
    this.showBankControls = true,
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
  final ValueChanged<int> onSlotTap;
  final ValueChanged<int> onEmptySlotTap;
  final VoidCallback onOutputTap;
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
  final bool showBankControls;

  @override
  Widget build(BuildContext context) {
    if (chain.length == 32) return _buildGrid(context);
    return _buildLegacy(context);
  }

  Widget _buildLegacy(BuildContext context) {
    return ColoredBox(
      color: _stageBg,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final useCompact =
              constraints.maxHeight < 420 ||
              (constraints.maxHeight < 560 && constraints.maxWidth < 830);
          final layout = useCompact
              ? _StageLayout.compact
              : _StageLayout.regular;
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
                        showBankControls: showBankControls,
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
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          key: const ValueKey('routing-wires'),
                          painter: _RoutingWirePainter(
                            layout: layout,
                            branchClosed: branchClosed,
                          ),
                        ),
                      ),
                    ),
                    _laneCard('In', '2', layout.main0Y),
                    _lanePlusCard(layout.branch0Y),
                    _laneCard('Ret', '1', layout.main1Y),
                    _lanePlusCard(layout.branch1Y),
                    for (var i = 0; i < 6; i++)
                      _blockAt(
                        slot: i,
                        centerX: layout.main0Centers[i],
                        centerY: layout.main0Y,
                        rowOffset: 0,
                        index: i,
                      ),
                    for (var i = 0; i < 2; i++)
                      _blockAt(
                        slot: 6 + i,
                        centerX: layout.branch0Centers[i],
                        centerY: layout.branch0Y,
                        rowOffset: 0,
                        index: 6 + i,
                      ),
                    for (var i = 0; i < 4; i++)
                      _blockAt(
                        slot: 8 + i,
                        centerX: layout.main1Centers[i],
                        centerY: layout.main1Y,
                        rowOffset: 8,
                        index: i,
                      ),
                    for (var i = 0; i < 4; i++)
                      _blockAt(
                        slot: 12 + i,
                        centerX: layout.branch1Centers[i],
                        centerY: layout.branch1Y,
                        rowOffset: 8,
                        index: 4 + i,
                      ),
                    _outputBlock(0, layout.main0Y, layout),
                    _outputBlock(1, layout.branch0Y, layout),
                    _outputBlock(2, layout.main1Y, layout),
                    _outputBlock(3, layout.branch1Y, layout),
                    _outputLabel('Out', '3/4', layout.main0Y, layout),
                    _outputLabel('Out', '1/2', layout.branch0Y, layout),
                    _outputLabel('Out', '3/4', layout.main1Y, layout),
                    _outputLabel('Out', '1/2', layout.branch1Y, layout),
                    _inlineAdd(0, layout.branch0Y),
                    _inlineAdd(1, layout.branch1Y),
                    _removeBranchButton(0, layout.branch0Y, layout),
                    _removeBranchButton(1, layout.branch1Y, layout),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }


  Widget _buildGrid(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact =
            constraints.maxWidth < 900 || constraints.maxHeight < 480;
        final layout = compact ? _StageLayout.compact : _StageLayout.regular;
        final barHeight = compact ? 44.0 : 38.0;
        final footerHeight = compact ? 42.0 : 50.0;
        final gap = compact ? 4.0 : 8.0;

        return ColoredBox(
          color: _stageBg,
          child: Padding(
            padding: EdgeInsets.all(compact ? 4 : 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: barHeight,
                  child: _RoutingTopBar(
                    layout: layout,
                    activeCode: activeCode,
                    activeName: activeName,
                    selectedBank: selectedBank,
                    showAllBanks: showAllBanks,
                    showBankControls: showBankControls,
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
                const SizedBox(height: 6),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, gridConstraints) {
                      final cellWidth =
                          (gridConstraints.maxWidth - gap * 7) / 8;
                      final cellHeight =
                          (gridConstraints.maxHeight - gap * 3) / 4;
                      final aspect = cellHeight <= 0
                          ? 1.0
                          : cellWidth / cellHeight;
                      return GridView.builder(
                        key: const ValueKey('rig-chain-grid'),
                        padding: EdgeInsets.zero,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate:
                            SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 8,
                          crossAxisSpacing: gap,
                          mainAxisSpacing: gap,
                          childAspectRatio: aspect,
                        ),
                        itemCount: 32,
                        itemBuilder: (context, slot) => _gridBlockAt(slot),
                      );
                    },
                  ),
                ),
                SizedBox(
                  height: footerHeight,
                  child: Row(
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(left: 8, right: 12),
                        child: Text(
                          'OUTPUT',
                          style: TextStyle(
                            color: Color(0xFF9CA3AF),
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.0,
                          ),
                        ),
                      ),
                      for (var i = 0; i < outputs.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: SizedBox(
                            width: 42,
                            height: 42,
                            child: _SignalBlockTile(
                              key: ValueKey('rig-output-$i'),
                              block: outputs[i],
                              onTap: onOutputTap,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _gridBlockAt(int slot) {
    final rowOffset = (slot ~/ 8) * 8;
    final column = slot % 8;
    final block = chain[slot];
    final tile = _SignalBlockTile(
      key: ValueKey('rig-block-${block?.id ?? 'empty'}-$rowOffset-$column'),
      block: block,
      onTap: block == null
          ? () => onEmptySlotTap(slot)
          : () => onSlotTap(slot),
    );
    final canMove = onMoveSlot != null;

    return DragTarget<int>(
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
        return Center(
          child: SizedBox.expand(
            child: Stack(
              alignment: Alignment.center,
              children: [
                moving,
                if (candidates.isNotEmpty)
                  Positioned.fill(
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
            ),
          ),
        );
      },
    );
  }

  Widget _laneCard(String topLabel, String bottomLabel, double centerY) {
    return Positioned(
      left: _cardLeft,
      top: centerY - _cardHeight / 2,
      width: _cardWidth,
      height: _cardHeight,
      child: Container(
        decoration: BoxDecoration(
          color: _stageCard,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              topLabel,
              style: const TextStyle(
                color: Color(0xFFD4D4D4),
                fontSize: 10.5,
                fontWeight: FontWeight.w500,
              ),
            ),
            Text(
              bottomLabel,
              style: const TextStyle(
                color: Color(0xFFF2F2F2),
                fontSize: 13,
                fontWeight: FontWeight.w800,
                height: 1.08,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _lanePlusCard(double centerY) {
    return Positioned(
      left: _cardLeft,
      top: centerY - _cardHeight / 2,
      width: _cardWidth,
      height: _cardHeight,
      child: Material(
        color: _stageCard,
        borderRadius: BorderRadius.circular(8),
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
      left: centerX - _blockSize / 2,
      top: centerY - _blockSize / 2,
      child: child,
    );
  }

  Widget _outputBlock(int group, double centerY, _StageLayout layout) {
    return Positioned(
      left: layout.outputX - _blockSize / 2,
      top: centerY - _blockSize / 2,
      child: _SignalBlockTile(
        key: ValueKey('rig-output-$group'),
        block: outputs[group],
        onTap: onOutputTap,
      ),
    );
  }

  Widget _outputLabel(
    String topLabel,
    String bottomLabel,
    double centerY,
    _StageLayout layout,
  ) {
    return Positioned(
      left: layout.outputLabelX,
      top: centerY - 17,
      width: layout.outputLabelWidth,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            topLabel,
            style: const TextStyle(
              color: Color(0xFFD4D4D4),
              fontSize: 10.5,
              fontWeight: FontWeight.w500,
              height: 1.05,
            ),
          ),
          Text(
            bottomLabel,
            style: const TextStyle(
              color: Color(0xFFF2F2F2),
              fontSize: 13,
              fontWeight: FontWeight.w800,
              height: 1.12,
            ),
          ),
        ],
      ),
    );
  }

  Widget _inlineAdd(int group, double centerY) {
    return Positioned(
      left: _inlineAddX - _blockSize / 2,
      top: centerY - _blockSize / 2,
      child: _AddTile(
        key: ValueKey('rig-add-branch-$group'),
        onTap: onAddTap,
        tooltip: 'Add an effect to this branch',
      ),
    );
  }

  Widget _removeBranchButton(int group, double centerY, _StageLayout layout) {
    return Positioned(
      left: layout.branchHitLeft,
      top: centerY - _blockSize / 2 - layout.branchHitSize / 2,
      child: _BranchToggleButton(
        key: ValueKey('rig-remove-branch-$group'),
        closed: branchClosed[group],
        hitSize: layout.branchHitSize,
        onTap: () => onToggleBranch(group),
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
    this.showBankControls = true,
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
  final bool showBankControls;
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
    final stepWidth = compact ? 40.0 : 31.0;
    final saveWidth = compact ? 38.0 : 30.0;
    final menuWidth = compact ? 32.0 : 27.0;
    final bankWidth = compact ? 26.0 : 25.0;
    final bankHeight = compact ? 40.0 : 30.0;
    final allWidth = compact ? 28.0 : 31.0;
    final allHeight = compact ? 40.0 : 31.0;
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
          if (showBankControls) ...[
          SizedBox(width: compact ? 5 : 7),
          for (final letter in _bankLetters)
            _bankButton(letter, bankWidth, bankHeight, compact),
          Container(
            width: 1,
            height: compact ? 24 : 18,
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
        width: _blockSize,
        height: _blockSize,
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
                  ? _FadersIcon(color: iconColor, size: 27)
                  : Icon(value.icon, color: iconColor, size: 27),
            ),
          ),
        ),
      ),
    );
  }
}

class _AddTile extends StatelessWidget {
  const _AddTile({super.key, required this.onTap, required this.tooltip});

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
            width: _blockSize,
            height: _blockSize,
            child: Center(
              child: Icon(
                Icons.add_rounded,
                color: Color(0xFFD6D6D6),
                size: 26,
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
  });

  final bool closed;
  final double hitSize;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: closed ? 'Reopen branch' : 'Close branch',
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
  const _RoutingWirePainter({required this.layout, required this.branchClosed});

  final _StageLayout layout;
  final List<bool> branchClosed;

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
    final closedWire = _wirePaint(const Color(0xFF565656));
    final node = Paint()
      ..color = const Color(0xFFE6E6E6)
      ..style = PaintingStyle.fill;
    final closedNode = Paint()
      ..color = const Color(0xFF6A6A6A)
      ..style = PaintingStyle.fill;

    _drawPathGroup(
      canvas,
      wire,
      closedWire,
      node,
      closedNode,
      mainY: layout.main0Y,
      branchY: layout.branch0Y,
      splitX: layout.split0X,
      closed: _isClosed(0),
    );
    _drawPathGroup(
      canvas,
      wire,
      closedWire,
      node,
      closedNode,
      mainY: layout.main1Y,
      branchY: layout.branch1Y,
      splitX: layout.split1X,
      closed: _isClosed(1),
    );
  }

  void _drawPathGroup(
    Canvas canvas,
    Paint wire,
    Paint closedWire,
    Paint node,
    Paint closedNode, {
    required double mainY,
    required double branchY,
    required double splitX,
    required bool closed,
  }) {
    const corner = _stageCorner;
    const leftX = _leftLoopX;
    const addLeft = _inlineAddX - _blockSize / 2;
    const addRight = _inlineAddX + _blockSize / 2;
    final topY = mainY + layout.loopDrop;
    final branchWire = closed ? closedWire : wire;
    final branchNode = closed ? closedNode : node;

    // Upper lane, left to right through the blocks and the output.
    canvas.drawLine(
      Offset(_wireStartX, mainY),
      Offset(layout.outputLabelX, mainY),
      wire,
    );
    // Lower branch lane, left to right from the add tile.
    canvas.drawLine(
      Offset(addRight, branchY),
      Offset(layout.outputLabelX, branchY),
      branchWire,
    );

    // Split from the upper lane, loop down and back to the left, then enter
    // the lower lane so the signal keeps moving left to right.
    final loop = Path()
      ..moveTo(splitX, mainY)
      ..lineTo(splitX, topY - corner)
      ..quadraticBezierTo(splitX, topY, splitX - corner, topY)
      ..lineTo(leftX + corner, topY)
      ..quadraticBezierTo(leftX, topY, leftX, topY + corner)
      ..lineTo(leftX, branchY - corner)
      ..quadraticBezierTo(leftX, branchY, leftX + corner, branchY)
      ..lineTo(addLeft, branchY);
    canvas.drawPath(loop, branchWire);

    canvas.drawCircle(Offset(splitX, mainY), 4.1, node);
    canvas.drawCircle(Offset(layout.outputNodeX, mainY), 4.1, node);
    canvas.drawCircle(Offset(layout.outputNodeX, branchY), 4.1, branchNode);
  }

  @override
  bool shouldRepaint(covariant _RoutingWirePainter oldDelegate) {
    if (oldDelegate.layout != layout) return true;
    if (oldDelegate.branchClosed.length != branchClosed.length) return true;
    for (var i = 0; i < branchClosed.length; i++) {
      if (oldDelegate.branchClosed[i] != branchClosed[i]) return true;
    }
    return false;
  }
}
