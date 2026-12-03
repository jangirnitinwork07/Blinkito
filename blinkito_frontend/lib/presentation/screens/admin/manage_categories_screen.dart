import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/product_model.dart';
import '../../../providers/admin_provider.dart';
import '../../widgets/admin_shell.dart';
import '../../widgets/admin_widgets.dart';
import '../../widgets/common_widgets.dart';

/// Create, rename, reorder, hide and delete store categories.
class ManageCategoriesScreen extends StatefulWidget {
  const ManageCategoriesScreen({super.key});

  @override
  State<ManageCategoriesScreen> createState() => _ManageCategoriesScreenState();
}

class _ManageCategoriesScreenState extends State<ManageCategoriesScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<AdminProvider>().loadCategories());
  }

  Future<void> _openForm([CategoryModel? existing]) async {
    final admin = context.read<AdminProvider>();
    final result = await showDialog<CategoryModel>(
      context: context,
      builder: (_) => _CategoryDialog(existing: existing, nextSortOrder: admin.categories.length),
    );
    if (result == null || !mounted) return;
    final error = await admin.saveCategory(result, id: existing?.id);
    if (mounted) {
      showSnack(context, error ?? (existing == null ? 'Category created' : 'Category updated'), error: error != null);
    }
  }

  Future<void> _toggle(CategoryModel c) async {
    final error = await context.read<AdminProvider>().saveCategory(
          CategoryModel(
            id: c.id,
            name: c.name,
            slug: c.slug,
            imageUrl: c.imageUrl,
            sortOrder: c.sortOrder,
            isActive: !c.isActive,
          ),
          id: c.id,
        );
    if (mounted && error != null) showSnack(context, error, error: true);
  }

  Future<void> _delete(CategoryModel c) async {
    final ok = await confirmDialog(
      context,
      title: 'Delete "${c.name}"?',
      message: (c.productCount ?? 0) > 0
          ? 'It still has ${c.productCount} products. Move or delete them first, or hide the category instead.'
          : 'This cannot be undone.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final error = await context.read<AdminProvider>().deleteCategory(c.id);
    if (mounted) showSnack(context, error ?? '${c.name} deleted', error: error != null);
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();
    final wide = Responsive.isWide(context);
    final pad = Responsive.value<double>(context, mobile: 12, tablet: 20, desktop: 24);
    final categories = admin.categories;

    Widget content;
    if (admin.isCategoriesLoading && categories.isEmpty) {
      content = const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator()));
    } else if (categories.isEmpty) {
      content = EmptyState(
        icon: Icons.category_outlined,
        title: 'No categories yet',
        actionLabel: 'Create category',
        onAction: _openForm,
      );
    } else {
      content = AdminCard(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          children: [
            for (var i = 0; i < categories.length; i++) ...[
              if (i > 0) const Divider(),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                leading: Opacity(
                  opacity: categories[i].isActive ? 1 : 0.5,
                  child: ProductThumb(url: categories[i].imageUrl, size: 48),
                ),
                title: Text(categories[i].name, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(
                  '${categories[i].productCount ?? 0} products · position ${categories[i].sortOrder}'
                  '${categories[i].isActive ? '' : ' · hidden'}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (wide) Text(categories[i].isActive ? 'Visible' : 'Hidden',
                        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                    Switch(value: categories[i].isActive, onChanged: (_) => _toggle(categories[i])),
                    IconButton(
                      tooltip: 'Edit',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => _openForm(categories[i]),
                    ),
                    IconButton(
                      tooltip: 'Delete',
                      icon: const Icon(Icons.delete_outline_rounded, color: AppColors.error),
                      onPressed: () => _delete(categories[i]),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      );
    }

    return AdminShell(
      section: AdminSection.categories,
      title: 'Categories',
      actions: [
        if (wide)
          ElevatedButton.icon(
            onPressed: _openForm,
            icon: const Icon(Icons.add_rounded),
            label: const Text('New category'),
          ),
      ],
      floatingActionButton: wide
          ? null
          : FloatingActionButton.extended(
              backgroundColor: AppColors.action,
              foregroundColor: Colors.white,
              onPressed: _openForm,
              icon: const Icon(Icons.add_rounded),
              label: const Text('New category'),
            ),
      child: RefreshIndicator(
        onRefresh: admin.loadCategories,
        child: ListView(
          padding: EdgeInsets.fromLTRB(pad, pad, pad, 96),
          children: [
            ResponsiveWrapper(maxWidth: 900, child: content),
          ],
        ),
      ),
    );
  }
}

class _CategoryDialog extends StatefulWidget {
  const _CategoryDialog({this.existing, required this.nextSortOrder});
  final CategoryModel? existing;
  final int nextSortOrder;

  @override
  State<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends State<_CategoryDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _image = TextEditingController(text: widget.existing?.imageUrl ?? '');
  late final _order = TextEditingController(text: '${widget.existing?.sortOrder ?? widget.nextSortOrder}');
  late bool _active = widget.existing?.isActive ?? true;

  @override
  void dispose() {
    _name.dispose();
    _image.dispose();
    _order.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(
      context,
      CategoryModel(
        id: widget.existing?.id ?? 0,
        name: _name.text.trim(),
        slug: widget.existing?.slug ?? '',
        imageUrl: _image.text.trim().isEmpty ? null : _image.text.trim(),
        sortOrder: int.tryParse(_order.text.trim()) ?? 0,
        isActive: _active,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing == null ? 'New category' : 'Edit category'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                validator: (v) => (v == null || v.trim().length < 2) ? 'At least 2 characters' : null,
                decoration: const InputDecoration(labelText: 'Name *', hintText: 'e.g. Frozen Food'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _image,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(labelText: 'Image URL', prefixIcon: Icon(Icons.image_outlined)),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _order,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Position',
                  helperText: 'Lower numbers appear first on the Home screen',
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _active,
                onChanged: (v) => setState(() => _active = v),
                title: const Text('Visible in store'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        ElevatedButton(onPressed: _submit, child: Text(widget.existing == null ? 'Create' : 'Save')),
      ],
    );
  }
}
