import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/daos/category_dao.dart';
import '../../core/utils/currency_formatter.dart';
import '../../models/category.dart';
import '../../providers/auth_provider.dart';
import '../../providers/categories_provider.dart';

Future<bool> confirmCategoryRemoval(
    BuildContext context, WidgetRef ref, Category category) async {
  final notifier = ref.read(categoriesProvider.notifier);
  final currency = ref.read(authProvider).profile?.preferredCurrency ?? 'INR';
  final destinations = ref
      .read(categoriesProvider)
      .categories
      .where((candidate) => CategoryDao.canReassign(category, candidate))
      .toList();
  late final CategoryDeletionImpact impact;
  try {
    impact = await notifier.deletionImpact(category.id!);
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not check category usage.')));
    }
    return false;
  }
  if (!context.mounted) return false;

  var action = impact.hasDependencies
      ? CategoryRemoval.archive
      : CategoryRemoval.deleteEmpty;
  int? destination;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        scrollable: true,
        title: Text('Remove ${category.name}?'),
        content: impact.hasDependencies
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${impact.transactions} transactions totaling '
                      '${CurrencyFormatter.formatMinorUnits(impact.totalMinor, currency, locale: currency == 'INR' ? 'en_IN' : null)}'),
                  Text('${impact.budgets} budgets (used by Money Map)'),
                  Text('${impact.templates} transaction templates'),
                  Text('${impact.splits} split items'),
                  Text('${impact.children} subcategories'),
                  const SizedBox(height: 12),
                  RadioListTile<CategoryRemoval>(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                        'Archive and keep historical classifications'),
                    value: CategoryRemoval.archive,
                    groupValue: action,
                    onChanged: (value) => setState(() => action = value!),
                  ),
                  RadioListTile<CategoryRemoval>(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Move to Uncategorized'),
                    value: CategoryRemoval.uncategorized,
                    groupValue: action,
                    onChanged: impact.children == 0
                        ? (value) => setState(() => action = value!)
                        : null,
                  ),
                  RadioListTile<CategoryRemoval>(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Move to another category'),
                    value: CategoryRemoval.reassign,
                    groupValue: action,
                    onChanged: destinations.isEmpty
                        ? null
                        : (value) => setState(() => action = value!),
                  ),
                  if (action == CategoryRemoval.reassign)
                    DropdownButtonFormField<int>(
                      isExpanded: true,
                      decoration: const InputDecoration(
                          labelText: 'Destination category'),
                      value: destination,
                      items: [
                        for (final target in destinations)
                          DropdownMenuItem(
                              value: target.id, child: Text(target.name)),
                      ],
                      onChanged: (value) => setState(() => destination = value),
                    ),
                ],
              )
            : const Text('This category has no dependent records.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: action == CategoryRemoval.reassign && destination == null
                ? null
                : () => Navigator.pop(context, true),
            child:
                Text(action == CategoryRemoval.archive ? 'Archive' : 'Delete'),
          ),
        ],
      ),
    ),
  );

  if (confirmed != true || !context.mounted) return false;
  final success = await notifier.deleteCategory(
    category.id!,
    action: action,
    destinationId: destination,
    confirmedImpact: impact,
  );
  if (context.mounted) {
    final message = success
        ? (action == CategoryRemoval.archive
            ? 'Category archived.'
            : 'Category deleted.')
        : ref.read(categoriesProvider).errorMessage ??
            'Could not remove the category.';
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
  return success;
}
