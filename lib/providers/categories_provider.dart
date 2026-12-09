import '../core/profiles/profile_scope.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/database/daos/category_dao.dart';
import '../models/category.dart';
import 'transactions_provider.dart';
import 'budgets_provider.dart';

class CategoriesState {
  final List<Category> categories;
  final bool isLoading;
  final String? errorMessage;

  CategoriesState({
    required this.categories,
    this.isLoading = false,
    this.errorMessage,
  });

  List<Category> get availableCategories =>
      categories.where((category) => categoryIsAvailable(category)).toList();

  bool categoryIsAvailable(Category category) {
    final ancestors = <int?>{category.id};
    var current = category;
    while (true) {
      if (current.isArchived) return false;
      final parentId = current.parentId;
      if (parentId == null) return true;
      if (!ancestors.add(parentId)) return false;
      final parent = categories.where((item) => item.id == parentId).firstOrNull;
      if (parent == null) return false;
      current = parent;
    }
  }

  CategoriesState copyWith({
    List<Category>? categories,
    bool? isLoading,
    String? errorMessage,
  }) {
    return CategoriesState(
      categories: categories ?? this.categories,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
    );
  }
}

class CategoriesNotifier extends StateNotifier<CategoriesState> {
  late final CategoryDao _categoryDao = CategoryDao(
      databaseSource: _ref.read(financialDatabaseSourceProvider));
  final Ref _ref;

  CategoriesNotifier(this._ref) : super(CategoriesState(categories: [], isLoading: true)) {
    loadCategories();
  }

  Future<void> loadCategories() async {
    try {
      state = state.copyWith(isLoading: true);
      final list = await _categoryDao.getAllCategories();
      if (!mounted) return;
      state = CategoriesState(categories: list, isLoading: false);
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(isLoading: false, errorMessage: 'Failed to load categories: $e');
    }
  }

  Future<int?> addCategory(Category category) async {
    try {
      final id = await _categoryDao.insertCategory(category);
      await loadCategories();
      return id;
    } catch (e) {
      state = state.copyWith(errorMessage: 'Failed to add category: $e');
      return null;
    }
  }

  Future<bool> updateCategory(Category category) async {
    try {
      await _categoryDao.updateCategory(category);
      await loadCategories();
      return true;
    } catch (e) {
      state = state.copyWith(errorMessage: 'Failed to update category: $e');
      return false;
    }
  }

  Future<CategoryDeletionImpact> deletionImpact(int id) => _categoryDao.deletionImpact(id);

  Future<bool> restoreCategory(int id) async {
    try {
      if (await _categoryDao.restoreCategory(id) == 0) return false;
      await loadCategories();
      return true;
    } catch (e) {
      state = state.copyWith(errorMessage: 'Could not restore category: $e');
      return false;
    }
  }

  Future<bool> deleteCategory(int id, {
    required CategoryRemoval action,
    required CategoryDeletionImpact confirmedImpact,
    int? destinationId,
  }) async {
    try {
      final rowsDeleted = await _categoryDao.deleteCategory(id,
          action: action, destinationId: destinationId, confirmedImpact: confirmedImpact);
      if (rowsDeleted > 0) {
        await loadCategories();
        // Refresh transaction list since category mapping has changed
        await Future.wait([
          _ref.read(transactionsProvider.notifier).loadTransactions(),
          _ref.read(budgetsProvider.notifier).loadBudgetsForCurrentMonth(),
        ]);
        return true;
      }
      state = state.copyWith(errorMessage: 'Failed to delete category.');
      return false;
    } catch (e) {
      state = state.copyWith(errorMessage: 'Failed to delete category: $e');
      return false;
    }
  }
}

final categoriesProvider = StateNotifierProvider<CategoriesNotifier, CategoriesState>((ref) {
  ref.watch(financialDatabaseSourceProvider);
  return CategoriesNotifier(ref);
});
