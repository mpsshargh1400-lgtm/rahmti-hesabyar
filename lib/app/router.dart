import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/widgets/app_bottom_nav.dart';
import '../features/authentication/login_screen.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/finance/business_reports_screen.dart';
import '../features/finance/checks_screen.dart';
import '../features/finance/debts_screen.dart';
import '../features/finance/expense_screen.dart';
import '../features/finance/finance_screen.dart';
import '../features/finance/financial_accounts_screen.dart';
import '../features/finance/income_screen.dart';
import '../features/finance/person_detail_screen.dart';
import '../features/finance/person_form_screen.dart';
import '../features/finance/persons_screen.dart';
import '../features/finance/payment_screen.dart';
import '../features/finance/receipt_screen.dart';
import '../features/finance/reports_screen.dart';
import '../features/finance/transfer_screen.dart';
import '../features/inventory/inventory_screen.dart';
import '../features/inventory/product_detail_screen.dart';
import '../features/inventory/product_form_screen.dart';
import '../features/inventory/stock_entry_screen.dart';
import '../features/inventory/stock_exit_screen.dart';
import '../features/more/backup_screen.dart';
import '../features/more/integrity_screen.dart';
import '../features/more/more_screen.dart';
import '../features/more/roles_screen.dart';
import '../features/profile/profile_edit_screen.dart';
import '../features/sales/invoice_detail_screen.dart';
import '../features/sales/invoices_hub_screen.dart';
import '../features/sales/new_purchase_screen.dart';
import '../features/sales/new_sale_screen.dart';
import '../features/sales/orders_screen.dart';
import '../features/sales/purchase_detail_screen.dart';
import '../features/sales/sales_screen.dart';
import '../features/splash/splash_screen.dart';

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/profile',
        builder: (context, state) => const ProfileEditScreen(),
      ),
      // ── انبار و کالاها (مرحله ۲) ──
      GoRoute(
        path: '/inventory/new-product',
        builder: (context, state) => const ProductFormScreen(),
      ),
      GoRoute(
        path: '/inventory/product/:id',
        builder: (context, state) =>
            ProductDetailScreen(productId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/inventory/product/:id/edit',
        builder: (context, state) =>
            ProductFormScreen(productId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/inventory/stock-in',
        builder: (context, state) => StockEntryScreen(
          preselectedProductId: state.uri.queryParameters['product'],
        ),
      ),
      GoRoute(
        path: '/inventory/stock-out',
        builder: (context, state) => StockExitScreen(
          preselectedProductId: state.uri.queryParameters['product'],
        ),
      ),
      // ── مالی و حسابداری (مرحله ۳) ──
      GoRoute(
        path: '/finance/accounts',
        builder: (context, state) => const FinancialAccountsScreen(),
      ),
      GoRoute(
        path: '/finance/accounts/new',
        builder: (context, state) => const FinancialAccountsScreen(),
      ),
      GoRoute(
        path: '/finance/receipt',
        builder: (context, state) => ReceiptScreen(
          preselectedPersonId: state.uri.queryParameters['person'],
        ),
      ),
      GoRoute(
        path: '/finance/payment',
        builder: (context, state) => PaymentScreen(
          preselectedPersonId: state.uri.queryParameters['person'],
        ),
      ),
      GoRoute(
        path: '/finance/transfer',
        builder: (context, state) => const TransferScreen(),
      ),
      GoRoute(
        path: '/finance/income',
        builder: (context, state) => const IncomeScreen(),
      ),
      GoRoute(
        path: '/finance/expense',
        builder: (context, state) => const ExpenseScreen(),
      ),
      GoRoute(
        path: '/finance/persons',
        builder: (context, state) => const PersonsScreen(),
      ),
      GoRoute(
        path: '/finance/persons/new',
        builder: (context, state) => const PersonFormScreen(),
      ),
      GoRoute(
        path: '/finance/persons/:id',
        builder: (context, state) =>
            PersonDetailScreen(personId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/finance/persons/:id/edit',
        builder: (context, state) =>
            PersonFormScreen(personId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/finance/debts',
        builder: (context, state) => const DebtsScreen(),
      ),
      GoRoute(
        path: '/finance/checks',
        builder: (context, state) => const ChecksScreen(),
      ),
      GoRoute(
        path: '/finance/reports',
        builder: (context, state) => const ReportsScreen(),
      ),
      // ── فروش، خرید و سفارش‌ها (مرحله ۴) ──
      GoRoute(
        path: '/sales/new',
        builder: (context, state) => const NewSaleScreen(),
      ),
      GoRoute(
        path: '/sales/invoice/:id',
        builder: (context, state) =>
            InvoiceDetailScreen(invoiceId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/purchases/new',
        builder: (context, state) => const NewPurchaseScreen(),
      ),
      GoRoute(
        path: '/purchases/invoice/:id',
        builder: (context, state) =>
            PurchaseDetailScreen(purchaseId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/invoices',
        builder: (context, state) => const InvoicesHubScreen(),
      ),
      GoRoute(
        path: '/orders',
        builder: (context, state) => const OrdersScreen(),
      ),
      GoRoute(
        path: '/reports/business',
        builder: (context, state) => const BusinessReportsScreen(),
      ),
      // ── کنترل کیفیت، امنیت و انتشار (مرحله ۵) ──
      GoRoute(
        path: '/more/integrity',
        builder: (context, state) => const IntegrityScreen(),
      ),
      GoRoute(
        path: '/more/roles',
        builder: (context, state) => const RolesScreen(),
      ),
      GoRoute(
        path: '/more/backup',
        builder: (context, state) => const BackupScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            MainShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/home',
              builder: (context, state) => const DashboardScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/sales',
              builder: (context, state) => const SalesScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/inventory',
              builder: (context, state) => const InventoryScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/finance',
              builder: (context, state) => const FinanceScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/more',
              builder: (context, state) => const MoreScreen(),
            ),
          ]),
        ],
      ),
    ],
  );
});
