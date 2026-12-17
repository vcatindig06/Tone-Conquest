import 'package:flutter/material.dart';

const Color _stageBg = Color(0xFF030303);
const Color _stageBar = Color(0xFF171717);
const Color _stageCard = Color(0xFF1B1B1B);
const Color _stageWire = Color(0xFFD7D7D7);
const Color _stageAccent = Color(0xFFF4D21C);

const double _stageWidth = 688;
const double _stageHeight = 387;
const double _blockSize = 52;
const double _outputX = 604;
const double _outputNodeX = 637;
const double _outputLabelX = 646;
const double _wireStartX = 49;

const double _main0Y = 100;
const double _branch0Y = 192;
const double _main1Y = 260;
const double _branch1Y = 352;
const double _split0X = 390;
const double _split1X = 554;
const double _inlineAddX = 166;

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

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: _stageBg,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(
            width: _stageWidth,
            height: _stageHeight,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  top: 7,
                  left: 6,
                  width: _stageWidth - 12,
                  height: 31,
                  child: _RoutingTopBar(
                    activeCode: activeCode,
                    activeName: activeName,
                    selectedBank: selectedBank,
                    showAllBanks: showAllBanks,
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
                      painter: _RoutingWirePainter(branchClosed: branchClosed),
                    ),
                  ),
                ),
                _laneCard('In', '2', _main0Y),
                _lanePlusCard(_branch0Y),
                _laneCard('Ret', '1', _main1Y),
                _lanePlusCard(_branch1Y),
                for (var i = 0; i < 6; i++)
                  _blockAt(
                    slot: i,
                    centerX: const [84.0, 192.0, 268.0, 352.0, 428.0, 504.0][i],
                    centerY: _main0Y,
                    rowOffset: 0,
                    index: i,
                  ),
                for (var i = 0; i < 2; i++)
                  _blockAt(
                    slot: 6 + i,
                    centerX: const [360.0, 440.0][i],
                    centerY: _branch0Y,
                    rowOffset: 0,
                    index: 6 + i,
                  ),
                for (var i = 0; i < 4; i++)
                  _blockAt(
                    slot: 8 + i,
                    centerX: const [84.0, 216.0, 432.0, 504.0][i],
                    centerY: _main1Y,
                    rowOffset: 8,
                    index: i,
                  ),
                for (var i = 0; i < 4; i++)
                  _blockAt(
                    slot: 12 + i,
                    centerX: const [350.0, 406.0, 462.0, 518.0][i],
                    centerY: _branch1Y,
                    rowOffset: 8,
                    index: 4 + i,
                  ),
                _outputBlock(0, _main0Y),
                _outputBlock(1, _branch0Y),
                _outputBlock(2, _main1Y),
                _outputBlock(3, _branch1Y),
                _outputLabel('Out', '3/4', _main0Y),
                _outputLabel('Out', '1/2', _branch0Y),
                _outputLabel('Out', '3/4', _main1Y),
                _outputLabel('Out', '1/2', _branch1Y),
                _inlineAdd(0, _branch0Y),
                _inlineAdd(1, _branch1Y),
                _removeBranchButton(0, _branch0Y),
                _removeBranchButton(1, _branch1Y),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _laneCard(String topLabel, String bottomLabel, double centerY) {
    return Positioned(
      left: 7,
      top: centerY - 29,
      width: 42,
      height: 58,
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
      left: 7,
      top: centerY - 29,
      width: 42,
      height: 58,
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
    return Positioned(
      left: centerX - _blockSize / 2,
      top: centerY - _blockSize / 2,
      child: _SignalBlockTile(
        key: ValueKey('rig-block-${block?.id ?? 'empty'}-$rowOffset-$index'),
        block: block,
        onTap: block == null
            ? () => onEmptySlotTap(slot)
            : () => onSlotTap(slot),
      ),
    );
  }

  Widget _outputBlock(int group, double centerY) {
    return Positioned(
      left: _outputX - _blockSize / 2,
      top: centerY - _blockSize / 2,
      child: _SignalBlockTile(
        key: ValueKey('rig-output-$group'),
        block: outputs[group],
        onTap: onOutputTap,
      ),
    );
  }

  Widget _outputLabel(String topLabel, String bottomLabel, double centerY) {
    return Positioned(
      left: _outputLabelX,
      top: centerY - 17,
      width: 42,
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

  Widget _removeBranchButton(int group, double centerY) {
    return Positioned(
      left: _outputX + _blockSize / 2 - 13,
      top: centerY - _blockSize / 2 - 9,
      child: _BranchToggleButton(
        key: ValueKey('rig-remove-branch-$group'),
        closed: branchClosed[group],
        onTap: () => onToggleBranch(group),
      ),
    );
  }
}

class _RoutingTopBar extends StatelessWidget {
  const _RoutingTopBar({
    required this.activeCode,
    required this.activeName,
    required this.selectedBank,
    required this.showAllBanks,
    required this.triggerKey,
    required this.onPresetTap,
    required this.onSave,
    required this.onPrevious,
    required this.onNext,
    required this.onBankSelected,
    required this.onAllBanks,
    required this.onMenuAction,
  });

  final String activeCode;
  final String activeName;
  final String selectedBank;
  final bool showAllBanks;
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
          ),
          _TopIconButton(
            icon: Icons.chevron_right_rounded,
            tooltip: 'Next preset',
            onTap: onNext,
          ),
          Container(
            width: 1,
            height: 17,
            color: const Color(0x1FFFFFFF),
            margin: const EdgeInsets.symmetric(horizontal: 4),
          ),
          Expanded(
            child: Tooltip(
              message: 'Choose preset',
              child: InkWell(
                key: triggerKey,
                onTap: onPresetTap,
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
                      const SizedBox(width: 6),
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
                      const Icon(
                        Icons.arrow_drop_down_rounded,
                        color: Color(0xFFA8A8A8),
                        size: 19,
                      ),
                    ],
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
            width: 30,
          ),
          SizedBox(
            width: 27,
            height: 31,
            child: PopupMenuButton<String>(
              tooltip: 'Preset options',
              padding: EdgeInsets.zero,
              position: PopupMenuPosition.under,
              color: const Color(0xFF1B1B1B),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              icon: const Icon(
                Icons.more_vert_rounded,
                color: Color(0xFFBDBDBD),
                size: 18,
              ),
              onSelected: onMenuAction,
              itemBuilder: (context) => const [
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
          const SizedBox(width: 7),
          for (final letter in _bankLetters) _bankButton(letter),
          Container(
            width: 1,
            height: 18,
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
              child: const SizedBox(
                width: 31,
                height: 27,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'All',
                          style: TextStyle(
                            color: Color(0xFFE4E4E4),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            height: 1.0,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'BANKS',
                          style: TextStyle(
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
          const SizedBox(width: 4),
        ],
      ),
    );
  }

  Widget _bankButton(String letter) {
    final selected = !showAllBanks && selectedBank == letter;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1.5),
      child: Material(
        color: selected ? _stageAccent : const Color(0xFF262626),
        borderRadius: BorderRadius.circular(4),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('preset-bank-$letter'),
          onTap: () => onBankSelected(letter),
          child: SizedBox(
            width: 25,
            height: 25,
            child: Center(
              child: Text(
                letter,
                style: TextStyle(
                  color: selected
                      ? const Color(0xFF141414)
                      : const Color(0xFFD0D0D0),
                  fontSize: 11.5,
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
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: 31,
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onTap,
          child: Center(
            child: Icon(icon, size: 19, color: const Color(0xFFBDBDBD)),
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
    required this.onTap,
  });

  final bool closed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: closed ? 'Reopen branch' : 'Close branch',
      child: Material(
        color: closed ? _stageAccent : const Color(0xFFC9C9C9),
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 18,
            height: 18,
            child: Icon(
              closed ? Icons.add_rounded : Icons.close_rounded,
              size: 13,
              color: const Color(0xFF1A1A1A),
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
  const _RoutingWirePainter({required this.branchClosed});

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
      mainY: _main0Y,
      branchY: _branch0Y,
      splitX: _split0X,
      closed: _isClosed(0),
    );
    _drawPathGroup(
      canvas,
      wire,
      closedWire,
      node,
      closedNode,
      mainY: _main1Y,
      branchY: _branch1Y,
      splitX: _split1X,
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
    const corner = 9.0;
    const leftX = 51.0;
    const addLeft = _inlineAddX - _blockSize / 2;
    const addRight = _inlineAddX + _blockSize / 2;
    final topY = mainY + 28;
    final branchWire = closed ? closedWire : wire;
    final branchNode = closed ? closedNode : node;

    // Upper lane, left to right through the blocks and the output.
    canvas.drawLine(
      Offset(_wireStartX, mainY),
      Offset(_outputLabelX, mainY),
      wire,
    );
    // Lower branch lane, left to right from the add tile.
    canvas.drawLine(
      Offset(addRight, branchY),
      Offset(_outputLabelX, branchY),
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
    canvas.drawCircle(Offset(_outputNodeX, mainY), 4.1, node);
    canvas.drawCircle(Offset(_outputNodeX, branchY), 4.1, branchNode);
  }

  @override
  bool shouldRepaint(covariant _RoutingWirePainter oldDelegate) {
    if (oldDelegate.branchClosed.length != branchClosed.length) return true;
    for (var i = 0; i < branchClosed.length; i++) {
      if (oldDelegate.branchClosed[i] != branchClosed[i]) return true;
    }
    return false;
  }
}
