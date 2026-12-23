import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../api.dart';
import '../i18n.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';

/// Add a product to the selected store, or edit [product]. Pops with the saved [ProductItem], or `true` when
/// the product was deleted.
class ProductFormScreen extends StatefulWidget {
  final ProductDetail? product;
  const ProductFormScreen({super.key, this.product});
  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  static const maxPhotos = 5;

  final form = GlobalKey<FormState>();
  final title = TextEditingController(), price = TextEditingController(), sale = TextEditingController();
  final stock = TextEditingController(text: '0'), sku = TextEditingController(), desc = TextEditingController();
  final photos = <(Uint8List, String)>[];
  final picked = <int>{};
  List<ProdCategory> cats = [];
  bool publish = true, busy = false;

  /// Photos the product already has (editing), in order; removing one here removes it on save.
  final kept = <({int id, String url})>[];
  bool photosChanged = false;

  ProductDetail? get editing => widget.product;

  /// Price, SKU and stock: editable for simple products (and new ones); variants keep theirs on the web.
  bool get pricing => editing?.simple ?? true;
  int get photoCount => kept.length + photos.length;

  @override
  void initState() {
    super.initState();
    final p = editing;
    if (p != null) {
      title.text = p.title;
      price.text = _num(p.regularPrice);
      sale.text = p.salePrice == null ? '' : _num(p.salePrice!);
      stock.text = '${p.stock}';
      sku.text = p.sku;
      desc.text = p.description;
      publish = !p.draft;
      picked.addAll(p.categoryIds);
      kept.addAll(p.images);
    }
    api.categories().then((c) => mounted ? setState(() => cats = c) : null).catchError((_) {});
  }

  static String _num(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  @override
  void dispose() {
    for (final c in [title, price, sale, stock, sku, desc]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> addPhotos(ImageSource source) async {
    final added = await tryPick(context, () async {
      final picker = ImagePicker();
      final files = source == ImageSource.camera
          ? [await picker.pickImage(source: source, maxWidth: 1600, imageQuality: 82)].whereType<XFile>().toList()
          : await picker.pickMultiImage(maxWidth: 1600, imageQuality: 82, limit: maxPhotos - photoCount);
      return [for (final f in files.take(maxPhotos - photoCount)) (await f.readAsBytes(), f.name.isEmpty ? 'photo.jpg' : f.name)];
    });
    if (added == null || added.isEmpty || !mounted) return;
    setState(() {
      photos.addAll(added);
      photosChanged = true;
    });
  }

  void pickSource() => showModalBottomSheet(
        context: context,
        backgroundColor: Colors.white,
        builder: (s) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(leading: const Icon(Icons.photo_camera_outlined), title: Text(tr('Take photo')), onTap: () {
              Navigator.pop(s);
              addPhotos(ImageSource.camera);
            }),
            ListTile(leading: const Icon(Icons.photo_library_outlined), title: Text(tr('Choose from gallery')), onTap: () {
              Navigator.pop(s);
              addPhotos(ImageSource.gallery);
            }),
          ]),
        ),
      );

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    if (editing != null && photosChanged && photoCount == 0) return toast(context, tr('Keep at least one photo.'));
    setState(() => busy = true);
    try {
      final p = editing == null ? await _create() : await _update(editing!);
      if (!mounted) return;
      toast(context, editing != null ? tr('Product saved') : (publish ? tr('Product added to your shop') : tr('Saved as draft')));
      Navigator.pop(context, p);
    } catch (e) {
      if (mounted) {
        toast(context, '$e');
        setState(() => busy = false);
      }
    }
  }

  Future<ProductItem> _update(ProductDetail p) => api.updateProduct(
        p.id,
        title: title.text.trim(),
        price: pricing ? double.parse(price.text) : null,
        salePrice: pricing && sale.text.trim().isNotEmpty ? double.parse(sale.text) : null,
        clearSalePrice: pricing && sale.text.trim().isEmpty,
        sku: pricing ? sku.text.trim() : null,
        stock: pricing ? int.tryParse(stock.text) ?? 0 : null,
        description: desc.text.trim(),
        publish: publish,
        categoryIds: picked.toList(),
        keepImageIds: photosChanged ? [for (final k in kept) k.id] : null,
        photos: photosChanged ? [for (final (b, n) in photos) (b, n)] : const [],
      );

  Future<void> delete() async {
    final p = editing!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(tr('Delete product?')),
        content: Text(tr('"{name}" will be removed from your shop. Past orders keep their details.', {'name': p.title})),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('Cancel'))),
          TextButton(onPressed: () => Navigator.pop(d, true), style: TextButton.styleFrom(foregroundColor: C.red), child: Text(tr('Delete'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => busy = true);
    try {
      await api.deleteProduct(p.id);
      if (!mounted) return;
      toast(context, tr('Product deleted'));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        toast(context, '$e');
        setState(() => busy = false);
      }
    }
  }

  Future<ProductItem> _create() => api.createProduct(
        title: title.text.trim(),
        price: double.parse(price.text),
        salePrice: sale.text.trim().isEmpty ? null : double.parse(sale.text),
        sku: sku.text.trim(),
        stock: int.tryParse(stock.text) ?? 0,
        description: desc.text.trim(),
        publish: publish,
        categoryIds: picked.toList(),
        photos: [for (final (b, n) in photos) (b, n)],
      );

  String? _money(String? v, {bool required = false}) {
    final t = (v ?? '').trim();
    if (t.isEmpty) return required ? tr('Required') : null;
    final n = double.tryParse(t);
    return n == null || n < 0 ? tr('Enter a valid amount') : null;
  }

  InputDecoration _dec(String label, {String? hint, String? prefix}) => InputDecoration(
        labelText: label,
        hintText: hint,
        prefixText: prefix,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: C.line)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: C.line)),
      );

  @override
  Widget build(BuildContext context) {
    final amount = [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))];
    return Scaffold(
      appBar: AppBar(
        title: Text(editing == null ? tr('New Product') : tr('Edit Product'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        actions: [
          if (editing != null) IconButton(tooltip: tr('Delete product'), onPressed: busy ? null : delete, icon: const Icon(Icons.delete_outline, color: C.red)),
        ],
      ),
      body: Form(
        key: form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          SectionLabel(tr('Photos')),
          SizedBox(
            height: 84,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (var i = 0; i < kept.length; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Stack(children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.network(kept[i].url, width: 84, height: 84, fit: BoxFit.cover, errorBuilder: (_, _, _) => Container(width: 84, height: 84, color: C.chip, child: const Icon(Icons.image_not_supported_outlined, color: C.neutral))),
                    ),
                    if (i == 0)
                      Positioned(left: 4, bottom: 4, child: Container(padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1), color: Colors.black54, child: Text(tr('COVER'), style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w700)))),
                    Positioned(
                      right: 0,
                      top: 0,
                      child: GestureDetector(
                        onTap: busy ? null : () => setState(() => (kept.removeAt(i), photosChanged = true)),
                        child: const CircleAvatar(radius: 11, backgroundColor: Colors.black54, child: Icon(Icons.close, size: 14, color: Colors.white)),
                      ),
                    ),
                  ]),
                ),
              for (var i = 0; i < photos.length; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Stack(children: [
                    ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.memory(photos[i].$1, width: 84, height: 84, fit: BoxFit.cover)),
                    if (i == 0 && kept.isEmpty)
                      Positioned(left: 4, bottom: 4, child: Container(padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1), color: Colors.black54, child: Text(tr('COVER'), style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w700)))),
                    Positioned(
                      right: 0,
                      top: 0,
                      child: GestureDetector(
                        onTap: busy ? null : () => setState(() => (photos.removeAt(i), photosChanged = true)),
                        child: const CircleAvatar(radius: 11, backgroundColor: Colors.black54, child: Icon(Icons.close, size: 14, color: Colors.white)),
                      ),
                    ),
                  ]),
                ),
              if (photoCount < maxPhotos)
                InkWell(
                  onTap: busy ? null : pickSource,
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    width: 84,
                    decoration: BoxDecoration(color: C.chip, borderRadius: BorderRadius.circular(8), border: Border.all(color: C.line)),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      const Icon(Icons.add_a_photo_outlined, color: C.sub),
                      const SizedBox(height: 4),
                      Text('${n(photoCount)}/${n(maxPhotos)}', style: const TextStyle(fontSize: 11, color: C.sub)),
                    ]),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 18),
          SectionLabel(tr('Details')),
          TextFormField(
            controller: title,
            textCapitalization: TextCapitalization.sentences,
            decoration: _dec(tr('Product name *')),
            validator: (v) => (v ?? '').trim().isEmpty ? tr('Required') : null,
          ),
          if (!pricing) ...[
            const SizedBox(height: 12),
            Text(tr('This product has variations (sizes, colours…). Edit their prices and stock on the web dashboard.'), style: const TextStyle(fontSize: 12, color: C.sub)),
          ],
          if (pricing) ...[
          const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: TextFormField(
                controller: price,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: amount,
                decoration: _dec(tr('Price *'), prefix: '$taka '),
                validator: (v) => _money(v, required: true),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: sale,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: amount,
                decoration: _dec(tr('Sale price'), prefix: '$taka '),
                validator: (v) {
                  final err = _money(v);
                  if (err != null || (v ?? '').trim().isEmpty) return err;
                  final p = double.tryParse(price.text);
                  return p != null && double.parse(v!) >= p ? tr('Must be below price') : null;
                },
              ),
            ),
          ]),
          const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: TextFormField(
                controller: stock,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: _dec(tr('Stock qty')),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: TextFormField(controller: sku, decoration: _dec('SKU', hint: tr('Optional')))),
          ]),
          ],
          const SizedBox(height: 12),
          TextFormField(
            controller: desc,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: _dec(tr('Description'), hint: tr("Size, material, what's in the box...")),
          ),
          if (cats.isNotEmpty) ...[
            const SizedBox(height: 18),
            SectionLabel(tr('Categories')),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final c in cats)
                FilterChip(
                  label: Text(c.name),
                  selected: picked.contains(c.id),
                  onSelected: (on) => setState(() => on ? picked.add(c.id) : picked.remove(c.id)),
                ),
            ]),
          ],
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(editing == null ? tr('Publish now') : tr('Published'), style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(publish ? tr('Visible in your shop') : tr('Draft: hidden from your shop until you publish it'), style: const TextStyle(fontSize: 12, color: C.sub)),
            value: publish,
            onChanged: busy ? null : (v) => setState(() => publish = v),
          ),
        ]),
      ),
      bottomNavigationBar: BottomAction(children: [
        PrimaryButton(busy ? tr('Saving...') : editing != null ? tr('Save Changes') : (publish ? tr('Add to Shop') : tr('Save Draft')), icon: Icons.check, onPressed: busy ? null : save),
      ]),
    );
  }
}
