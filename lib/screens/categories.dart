import 'package:flutter/material.dart';
import '../api.dart';
import '../i18n.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';

/// The store's product categories: add, rename and delete. Pops with `true` when anything changed.
class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});
  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  List<ProdCategory> cats = [];
  bool loading = true, changed = false;
  Object? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final c = await api.categories();
      if (mounted) setState(() => (cats = c, loading = false, error = null));
    } catch (e) {
      if (mounted) setState(() => (error = e, loading = false));
    }
  }

  String _parentName(ProdCategory c) => cats.where((p) => p.id == c.parentId).map((p) => p.name).firstOrNull ?? '';

  /// Asks for a name (and, for a new category, an optional parent). Returns null when cancelled.
  Future<({String name, int? parentId})?> _ask({ProdCategory? editing}) {
    final name = TextEditingController(text: editing?.name ?? '');
    int? parent;
    return showDialog<({String name, int? parentId})>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: Text(editing == null ? tr('New category') : tr('Rename category')),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: name,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: tr('Name')),
              onSubmitted: (v) => v.trim().isEmpty ? null : Navigator.pop(d, (name: v.trim(), parentId: parent)),
            ),
            if (editing == null && cats.isNotEmpty) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<int?>(
                initialValue: parent,
                decoration: InputDecoration(labelText: tr('Inside (optional)')),
                items: [
                  DropdownMenuItem<int?>(value: null, child: Text(tr('Top level'))),
                  for (final c in cats) DropdownMenuItem<int?>(value: c.id, child: Text(c.name, overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => set(() => parent = v),
              ),
            ],
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d), child: Text(tr('Cancel'))),
            TextButton(
              onPressed: () => name.text.trim().isEmpty ? null : Navigator.pop(d, (name: name.text.trim(), parentId: parent)),
              child: Text(editing == null ? tr('Add') : tr('Save')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    try {
      await action();
      changed = true;
      if (mounted) toast(context, done);
      await load();
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
  }

  Future<void> add() async {
    final r = await _ask();
    if (r != null) await _run(() => api.createCategory(r.name, parentId: r.parentId), tr('Category added'));
  }

  Future<void> rename(ProdCategory c) async {
    final r = await _ask(editing: c);
    if (r != null && r.name != c.name) await _run(() => api.renameCategory(c.id, r.name), tr('Category renamed'));
  }

  Future<void> remove(ProdCategory c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(tr('Delete "{name}"?', {'name': c.name})),
        content: Text(c.productsCount == 0
            ? tr('It has no products.')
            : c.productsCount == 1
                ? tr('Its 1 product stays in your shop; it just leaves this category.')
                : tr('Its {n} products stay in your shop; they just leave this category.', {'n': c.productsCount})),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Cancel'))),
          TextButton(onPressed: () => Navigator.pop(d, true), style: TextButton.styleFrom(foregroundColor: C.red), child: Text(tr('Delete'))),
        ],
      ),
    );
    if (ok == true) await _run(() => api.deleteCategory(c.id), tr('Category deleted'));
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) Navigator.pop(context, changed);
        },
        child: Scaffold(
          appBar: AppBar(title: Text(tr('Categories'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
          floatingActionButton: FloatingActionButton.extended(
            heroTag: 'add-category',
            onPressed: add,
            backgroundColor: C.primary,
            foregroundColor: Colors.white,
            icon: const Icon(Icons.add),
            label: Text(tr('Add Category'), style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          body: RefreshIndicator(
            onRefresh: load,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 88), physics: const AlwaysScrollableScrollPhysics(), children: [
              if (loading) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
              if (error != null) Center(child: Text('$error', style: const TextStyle(color: C.sub))),
              if (!loading && error == null && cats.isEmpty)
                Padding(padding: const EdgeInsets.all(40), child: Center(child: Text(tr('No categories yet. Add one to group your products.'), textAlign: TextAlign.center, style: const TextStyle(color: C.sub)))),
              for (final c in cats)
                AppCard(
                  child: Row(children: [
                    const Icon(Icons.folder_outlined, color: C.sub),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                        Text(
                          [
                            c.productsCount == 1 ? tr('1 product') : tr('{n} products', {'n': c.productsCount}),
                            if (_parentName(c).isNotEmpty) tr('in {name}', {'name': _parentName(c)}),
                            if (c.hidden) tr('hidden'),
                          ].join(' · '),
                          style: const TextStyle(fontSize: 12, color: C.sub),
                        ),
                      ]),
                    ),
                    IconButton(tooltip: tr('Rename'), onPressed: () => rename(c), icon: const Icon(Icons.edit_outlined, size: 20)),
                    IconButton(tooltip: tr('Delete'), onPressed: () => remove(c), icon: const Icon(Icons.delete_outline, size: 20, color: C.red)),
                  ]),
                ),
            ]),
          ),
        ),
      );
}
