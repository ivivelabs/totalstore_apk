import 'package:flutter/material.dart';
import '../api.dart';
import '../i18n.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'categories.dart';
import 'create_order.dart';
import 'product_form.dart';

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key});
  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  final items = <ProductItem>[];
  List<ProdCategory> cats = [];
  int cat = 0; // 0 = all, otherwise index+1 into cats
  String query = '';
  int page = 1, units = 0, total = 0;
  bool more = false, loading = true, loadingMore = false;
  Object? error;

  @override
  void initState() {
    super.initState();
    loadCategories();
    refresh();
  }

  void loadCategories() => api.categories().then((c) => mounted ? setState(() => (cats = c.take(6).toList(), cat = 0)) : null).catchError((_) {});

  Future<void> manageCategories() async {
    final changed = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const CategoriesScreen()));
    if (changed == true) {
      cat = 0; // the category list is about to change under it
      loadCategories();
      refresh();
    }
  }

  /// Opens the product's edit form; refreshes the list when it was saved or deleted.
  Future<void> editProduct(ProductItem item) async {
    try {
      final detail = await api.product(item.id);
      if (!mounted) return;
      final r = await Navigator.push<Object>(context, MaterialPageRoute(builder: (_) => ProductFormScreen(product: detail)));
      if (r != null) refresh();
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
  }

  /// Counts the list requests, so a slow answer to an older search or filter is dropped.
  int asked = 0;

  /// The search or filter changed: the old rows don't belong to it.
  void restart() {
    items.clear();
    more = false;
    refresh();
  }

  Future<void> refresh() async {
    final ask = ++asked;
    setState(() {
      loading = items.isEmpty;
      error = null;
    });
    try {
      final r = await api.products(search: query, category: cat == 0 ? null : cats[cat - 1].id, all: true);
      if (!mounted || ask != asked) return;
      setState(() {
        items
          ..clear()
          ..addAll(r.items);
        more = r.more;
        page = 1;
        units = r.meta['units_total'] ?? 0;
        total = r.meta['total'] ?? r.items.length;
        loading = false;
      });
    } catch (e) {
      if (mounted && ask == asked) setState(() => (error = e, loading = false));
    }
  }

  Future<void> loadMore() async {
    final ask = asked;
    setState(() => loadingMore = true);
    try {
      final r = await api.products(search: query, page: page + 1, category: cat == 0 ? null : cats[cat - 1].id, all: true);
      if (!mounted || ask != asked) return;
      setState(() {
        items.addAll(r.items);
        more = r.more;
        page++;
      });
    } catch (e) {
      if (mounted) toast(context, '$e');
    } finally {
      if (mounted) setState(() => loadingMore = false);
    }
  }

  Future<void> addProduct() async {
    final p = await Navigator.push<Object>(context, MaterialPageRoute(builder: (_) => const ProductFormScreen()));
    if (p != null) refresh();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          toolbarHeight: 64,
          title: Text(tr('Catalog'), style: Txt.title()),
          actions: [
            IconButton(tooltip: tr('Categories'), onPressed: manageCategories, icon: const Icon(Icons.folder_outlined)),
            const SizedBox(width: 8),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'add-product',
          onPressed: addProduct,
          backgroundColor: C.brand,
          foregroundColor: C.primary,
          icon: const Icon(Icons.add),
          label: Text(tr('Add Product'), style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
        body: RefreshIndicator(
          onRefresh: refresh,
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 88), physics: const AlwaysScrollableScrollPhysics(), children: [
            SearchField(tr('Search products...'), onSubmitted: (v) {
              query = v.trim();
              restart();
            }),
            const SizedBox(height: 12),
            FilterChips([tr('All'), ...cats.map((c) => c.name)], cat, (i) {
              cat = i;
              restart();
            }),
            const SizedBox(height: 14),
            SectionLabel(tr('Showing {n} items', {'n': total}), trailing: Text('● ${tr('{n} UNITS TOTAL', {'n': units})}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: C.secondary))),
            if (loading) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
            if (error != null)
              Center(
                child: Column(children: [
                  Text('$error', textAlign: TextAlign.center, style: const TextStyle(color: C.sub)),
                  OutlinedButton(onPressed: refresh, child: Text(tr('Retry'))),
                ]),
              ),
            if (!loading && error == null && items.isEmpty) Padding(padding: const EdgeInsets.all(40), child: Center(child: Text(tr('No products found.'), style: const TextStyle(color: C.sub)))),
            for (final p in items) ProductCard(p, onEdit: () => editProduct(p)),
            if (more) Center(child: loadingMore ? const CircularProgressIndicator() : TextButton(onPressed: loadMore, child: Text(tr('Load more')))),
          ]),
        ),
      );
}

class ProductThumb extends StatelessWidget {
  final ProductItem p;
  final double size;
  const ProductThumb(this.p, {super.key, this.size = 64});
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: size,
          height: size,
          color: C.chip,
          alignment: Alignment.center,
          child: p.imageUrl == null
              ? Text('${p.title.characters.take(2)}'.toUpperCase(), style: mono(size * .25, C.sub, FontWeight.w700))
              : Image.network(p.imageUrl!, width: size, height: size, fit: BoxFit.cover, errorBuilder: (_, _, _) => const Icon(Icons.image_not_supported_outlined, color: C.neutral)),
        ),
      );
}

class ProductCard extends StatelessWidget {
  final ProductItem p;

  /// Opens the edit form (the catalog screen); without it the card only shows details.
  final VoidCallback? onEdit;
  const ProductCard(this.p, {super.key, this.onEdit});
  @override
  Widget build(BuildContext context) {
    final low = p.stock <= 10;
    return AppCard(
      onTap: onEdit,
      child: Column(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ProductThumb(p),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              if (p.categories.isNotEmpty) Text(p.categories.join(' / '), style: const TextStyle(fontSize: 12, color: C.sub)),
              if (p.draft) Padding(padding: const EdgeInsets.only(top: 4), child: Pill(tr('Draft'), C.neutral, dot: false)),
              const SizedBox(height: 4),
              Text(money(p.price), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            ]),
          ),
          Pill(p.stock <= 0 ? tr('Out of stock') : tr('{n} in stock', {'n': p.stock}), p.stock <= 0 ? C.red : low ? C.orange : C.green, dot: false),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          GestureDetector(
            onTap: onEdit ?? () => _details(context),
            child: Text(onEdit != null ? tr('Edit →') : tr('View Details →'), style: const TextStyle(color: C.secondary, fontWeight: FontWeight.w600, fontSize: 12)),
          ),
          const Spacer(),
          SizedBox(
            height: 34,
            child: OutlinedButton.icon(
              onPressed: p.stock <= 0 || p.draft ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => CreateOrderScreen(product: p))),
              icon: const Icon(Icons.add, size: 16),
              label: Text(tr('Add to Order'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              style: OutlinedButton.styleFrom(foregroundColor: C.text, side: const BorderSide(color: C.line)),
            ),
          ),
          const SizedBox(width: 10),
          Text(p.sku, style: mono(10, C.sub)),
        ]),
      ]),
    );
  }

  void _details(BuildContext context) => showModalBottomSheet(
        context: context,
        backgroundColor: Colors.white,
        builder: (_) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [ProductThumb(p, size: 72), const SizedBox(width: 14), Expanded(child: Text(p.title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)))]),
            const SizedBox(height: 14),
            KeyValue(tr('Price'), money(p.price)),
            KeyValue(tr('In stock'), n(p.stock)),
            KeyValue('SKU', p.sku),
            if (p.categories.isNotEmpty) KeyValue(tr('Categories'), p.categories.join(', ')),
            const SizedBox(height: 8),
          ]),
        ),
      );
}
