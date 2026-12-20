import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/model/models.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/util/dates.dart';
import '../../core/util/money.dart';
import '../../ui/widgets.dart';

class ExpenseEditorScreen extends ConsumerStatefulWidget {
  const ExpenseEditorScreen({super.key, this.expenseId});
  final String? expenseId;

  @override
  ConsumerState<ExpenseEditorScreen> createState() => _ExpenseEditorScreenState();
}

class _ExpenseEditorScreenState extends ConsumerState<ExpenseEditorScreen> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  ExpenseCategory _category = ExpenseCategory.food;
  late DateTime _day;
  Expense? _original;
  late bool _loading = widget.expenseId != null;
  final _amountFocus = FocusNode();
  bool _missing = false;
  bool _saving = false;

  bool get _isNew => widget.expenseId == null;
  int? get _minor => parseMoney(_amount.text);
  bool get _valid => (_minor ?? 0) > 0;

  @override
  void initState() {
    super.initState();
    _day = dateOnly(ref.read(clockProvider)());
    _amount.addListener(() => setState(() {}));
    _load();
  }

  Future<void> _load() async {
    if (_isNew) {
      focusAfterRouteTransition(this, _amountFocus);
      return;
    }
    final e = await ref.read(expenseRepositoryProvider).get(widget.expenseId!);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (e == null) {
        _missing = true;
        return;
      }
      _original = e;
      _amount.text = minorToInput(e.amountMinor);
      _note.text = e.note;
      _category = e.category;
      _day = e.spentOn;
    });
  }

  bool get _dirty {
    final o = _original;
    if (o == null) return _amount.text.trim().isNotEmpty || _note.text.trim().isNotEmpty;
    return o.amountMinor != _minor || o.note != _note.text.trim() || o.category != _category || o.spentOn != _day;
  }

  Future<void> _save() async {
    if (!_valid || _saving) return;
    setState(() => _saving = true);
    final repo = ref.read(expenseRepositoryProvider);
    if (_original == null) {
      await repo.create(amountMinor: _minor!, category: _category, note: _note.text, spentOn: _day);
    } else {
      await repo.update(_original!.copyWith(
          amountMinor: _minor, category: _category, note: _note.text, spentOn: _day));
    }
    if (mounted) context.pop();
  }

  Future<void> _delete() async {
    final e = _original;
    if (e == null) return;
    final repo = ref.read(expenseRepositoryProvider);
    await repo.delete(e.id);
    if (!mounted) return;
    showAppSnackBar(context, 'Expense deleted', actionLabel: 'Undo', onAction: () => repo.upsert(e));
    context.pop();
  }

  Future<void> _pickDate() async {
    final now = ref.read(clockProvider)();
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(now.year - 10),
      lastDate: dateOnly(now).add(const Duration(days: 365)),
      helpText: 'Date spent',
    );
    if (picked != null) setState(() => _day = dateOnly(picked));
  }

  @override
  void dispose() {
    _amount.dispose();
    _amountFocus.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (_loading) return Scaffold(appBar: pushedAppBar(context, ''));
    if (_missing) {
      return Scaffold(
        appBar: pushedAppBar(context, 'Expense'),
        body: const Center(child: Text('This expense no longer exists.')),
      );
    }
    final today = dateOnly(ref.watch(clockProvider)());
    final yesterday = today.subtract(const Duration(days: 1));
    final isOther = _day != today && _day != yesterday;

    return PopScope(
      canPop: !_dirty || _saving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final discard = await confirmSimple(context,
            title: 'Discard changes?', message: 'This expense won\'t be saved.', confirm: 'Discard');
        if (discard && context.mounted) {
          setState(() => _saving = true);
          context.pop();
        }
      },
      child: Scaffold(
        appBar: pushedAppBar(context, _isNew ? 'New expense' : 'Edit expense', actions: [
          if (!_isNew)
            PopupMenuButton<String>(
              tooltip: 'More',
              icon: const Icon(Icons.more_vert_rounded),
              onSelected: (_) => _delete(),
              itemBuilder: (_) => [
                PopupMenuItem(value: 'delete', child: Text('Delete expense', style: TextStyle(color: c.danger))),
              ],
            ),
        ]),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(Space.screen, 4, Space.screen, 24),
          children: [
            const Overline('Amount'),
            TextField(
              controller: _amount,
              focusNode: _amountFocus,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
              style: PlannerText.displayNumber.copyWith(color: c.ink),
              decoration: InputDecoration(
                prefixText: '₹ ',
                prefixStyle: PlannerText.displayNumber.copyWith(color: c.muted),
                hintText: '0',
                hintStyle: PlannerText.displayNumber.copyWith(color: c.border),
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                errorText: _amount.text.isNotEmpty && _minor == null ? 'Use a number with up to 2 decimals' : null,
                contentPadding: const EdgeInsets.symmetric(vertical: 4),
              ),
            ),
            const SizedBox(height: 16),
            const Overline('Category'),
            const SizedBox(height: 8),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              // Height grows with the text size so labels never clip.
              mainAxisExtent: 52 + MediaQuery.textScalerOf(context).scale(13) * 1.4,
              children: [
                for (final cat in ExpenseCategory.values)
                  Semantics(
                    selected: cat == _category,
                    button: true,
                    inMutuallyExclusiveGroup: true,
                    label: cat.label,
                    excludeSemantics: true,
                    child: Material(
                      color: categoryTile(c, cat),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(Radii.tile),
                        side: cat == _category ? BorderSide(color: c.ink, width: 2) : BorderSide.none,
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(Radii.tile),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _category = cat);
                        },
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(categoryIcon(cat), color: c.ink),
                            const SizedBox(height: 6),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              child: Text(cat.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: PlannerText.label.copyWith(color: c.ink, fontSize: 13)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            const Overline('Date'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _DateChip(label: 'Today', selected: _day == today, onTap: () => setState(() => _day = today)),
                _DateChip(label: 'Yesterday', selected: _day == yesterday, onTap: () => setState(() => _day = yesterday)),
                _DateChip(
                  label: isOther ? DateFormat('EEE d MMM y').format(_day) : 'Pick date…',
                  icon: Icons.event_rounded,
                  selected: isOther,
                  onTap: _pickDate,
                ),
              ],
            ),
            const SizedBox(height: 20),
            const Overline('Note'),
            const SizedBox(height: 8),
            TextField(
              controller: _note,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'What was it for? (optional)'),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _save(),
            ),
          ],
        ),
        bottomNavigationBar: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: BottomActionBar(label: _isNew ? 'Add expense' : 'Save', onPressed: _valid ? _save : null),
        ),
      ),
    );
  }
}

class _DateChip extends StatelessWidget {
  const _DateChip({required this.label, required this.selected, required this.onTap, this.icon});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? c.ink : c.surface,
        shape: StadiumBorder(side: BorderSide(color: selected ? c.ink : c.border)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[Icon(icon, size: 18, color: selected ? c.bg : c.ink), const SizedBox(width: 6)],
                Flexible(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: PlannerText.label.copyWith(fontSize: 14, color: selected ? c.bg : c.ink)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
