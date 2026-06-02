import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const SmartBudgetApp());

class SmartBudgetApp extends StatelessWidget {
  const SmartBudgetApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SmartBudget',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: kNavy),
        useMaterial3: true,
        scaffoldBackgroundColor: kBg,
      ),
      home: const RootPage(),
    );
  }
}

// ── Models ────────────────────────────────────────────────────────────────────

class Transaction {
  final String id;
  String title, category;
  double amount;
  bool isIncome;
  IconData icon;
  Color color;
  DateTime date;

  Transaction({required this.id, required this.title, required this.amount, required this.isIncome, required this.icon, required this.color, required this.category, required this.date});

  Map<String, dynamic> toJson() => {
    'id': id, 'title': title, 'amount': amount,
    'isIncome': isIncome, 'category': category,
    'date': date.toIso8601String(),
  };

  static Transaction fromJson(Map<String, dynamic> m) {
    final idx = kCategories.indexWhere((c) => c['label'] == m['category']);
    final cat = kCategories[idx >= 0 ? idx : 0];
    return Transaction(
      id: m['id'] as String, title: m['title'] as String,
      amount: (m['amount'] as num).toDouble(), isIncome: m['isIncome'] as bool,
      icon: cat['icon'] as IconData, color: cat['color'] as Color,
      category: m['category'] as String, date: DateTime.parse(m['date'] as String),
    );
  }
}

class SavingsGoal {
  final String id;
  String title;
  double current, target;
  Color color;

  SavingsGoal({required this.id, required this.title, required this.current, required this.target, required this.color});

  Map<String, dynamic> toJson() => {
    'id': id, 'title': title, 'current': current,
    'target': target, 'color': color.toARGB32(),
  };

  static SavingsGoal fromJson(Map<String, dynamic> m) => SavingsGoal(
    id: m['id'] as String, title: m['title'] as String,
    current: (m['current'] as num).toDouble(), target: (m['target'] as num).toDouble(),
    color: Color(m['color'] as int),
  );
}

// ── Design Tokens ─────────────────────────────────────────────────────────────

const kNavy   = Color(0xFF0B1D3A);   // Azul marino principal
const kNavy2  = Color(0xFF1E3D6B);   // Azul marino claro (gradientes)
const kGold   = Color(0xFFE8A020);   // Dorado (ingresos, positivo)
const kRed    = Color(0xFFFF4B4B);   // Rojo (gastos, negativo)
const kBg     = Color(0xFFF5F7FA);   // Fondo de pantalla
const kText2  = Color(0xFF64748B);   // Texto secundario
const kText3  = Color(0xFFB8C5D3);   // Texto terciario / hint
const kBorder = Color(0xFFE8EDF4);   // Bordes suaves

const kShadow = [BoxShadow(color: Color(0x0D000000), blurRadius: 20, offset: Offset(0, 4))];

const kCategories = [
  {'label': 'Hogar',      'icon': Icons.home_rounded,           'color': Color(0xFF3B82F6)},
  {'label': 'Comida',     'icon': Icons.restaurant_rounded,     'color': Color(0xFFF59E0B)},
  {'label': 'Transporte', 'icon': Icons.directions_car_rounded, 'color': Color(0xFFEF4444)},
  {'label': 'Ocio',       'icon': Icons.movie_rounded,          'color': Color(0xFF8B5CF6)},
  {'label': 'Trabajo',    'icon': Icons.work_rounded,           'color': Color(0xFF10B981)},
  {'label': 'Salud',      'icon': Icons.favorite_rounded,       'color': Color(0xFFEC4899)},
  {'label': 'Compras',    'icon': Icons.shopping_bag_rounded,   'color': Color(0xFF06B6D4)},
  {'label': 'Otro',       'icon': Icons.category_rounded,       'color': Color(0xFF64748B)},
];

const kGoalColors = [
  Color(0xFF3B82F6), Color(0xFF10B981), Color(0xFF8B5CF6),
  Color(0xFFF59E0B), Color(0xFFEC4899), Color(0xFFEF4444),
];

const _kMonths = ['Ene','Feb','Mar','Abr','May','Jun','Jul','Ago','Sep','Oct','Nov','Dic'];

// ── Number Formatting ─────────────────────────────────────────────────────────

String _fmtMoney(double v, {bool compact = false, bool showSign = false}) {
  final neg  = v < 0;
  final abs  = v.abs();
  final sign = showSign ? (neg ? '-' : '+') : (neg ? '-' : '');
  if (compact) {
    if (abs >= 1000000) return '$sign\$${(abs / 1000000).toStringAsFixed(1)}M';
    if (abs >= 1000)    return '$sign\$${(abs / 1000).toStringAsFixed(0)}K';
    return '$sign\$${abs.toStringAsFixed(0)}';
  }
  final s = abs.toStringAsFixed(0);
  final b = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return '$sign\$$b';
}

// ── Root ──────────────────────────────────────────────────────────────────────

class RootPage extends StatefulWidget {
  const RootPage({super.key});
  @override
  State<RootPage> createState() => _RootPageState();
}

class _RootPageState extends State<RootPage> {
  int _index = 0;
  final List<Transaction> _txs   = [];
  final List<SavingsGoal> _goals = [];

  double get _income  => _txs.where((t) =>  t.isIncome).fold(0, (s, t) => s + t.amount);
  double get _expense => _txs.where((t) => !t.isIncome).fold(0, (s, t) => s + t.amount);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      final txsRaw   = p.getString('txs');
      final goalsRaw = p.getString('goals');
      if (txsRaw != null) {
        try { _txs.addAll((jsonDecode(txsRaw) as List).map((e) => Transaction.fromJson(e as Map<String, dynamic>))); } catch (_) {}
      }
      if (goalsRaw != null) {
        try { _goals.addAll((jsonDecode(goalsRaw) as List).map((e) => SavingsGoal.fromJson(e as Map<String, dynamic>))); } catch (_) {}
      }
    });
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('txs',   jsonEncode(_txs.map((t)   => t.toJson()).toList()));
    await p.setString('goals', jsonEncode(_goals.map((g) => g.toJson()).toList()));
  }

  void _addTx(Transaction t)  { setState(() => _txs.insert(0, t)); _save(); }
  void _editTx(Transaction t) { setState(() { final i = _txs.indexWhere((x) => x.id == t.id);    if (i != -1) _txs[i] = t;   }); _save(); }
  void _delTx(String id)      { setState(() => _txs.removeWhere((t) => t.id == id));               _save(); }
  void _addGoal(SavingsGoal g)  { setState(() => _goals.add(g)); _save(); }
  void _editGoal(SavingsGoal g) { setState(() { final i = _goals.indexWhere((x) => x.id == g.id); if (i != -1) _goals[i] = g; }); _save(); }
  void _delGoal(String id)      { setState(() => _goals.removeWhere((g) => g.id == id));            _save(); }

  void _showTxForm({Transaction? e}) => showModalBottomSheet(
    context: context, isScrollControlled: true, backgroundColor: Colors.transparent,
    builder: (_) => _TxForm(existing: e, onSave: (t) => e == null ? _addTx(t) : _editTx(t)),
  );
  void _showGoalForm({SavingsGoal? e}) => showModalBottomSheet(
    context: context, isScrollControlled: true, backgroundColor: Colors.transparent,
    builder: (_) => _GoalForm(existing: e, onSave: (g) => e == null ? _addGoal(g) : _editGoal(g)),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _index, children: [
        _HomePage(txs: _txs, goals: _goals, income: _income, expense: _expense, onAdd: () => _showTxForm()),
        _GastosPage(txs: _txs, onEdit: (t) => _showTxForm(e: t), onDel: _delTx),
        _AhorroPage(goals: _goals, onAdd: () => _showGoalForm(), onEdit: (g) => _showGoalForm(e: g), onDel: _delGoal),
        _MasPage(txs: _txs, goals: _goals),
      ]),
      floatingActionButton: _index < 3 ? FloatingActionButton(
        onPressed: () => _index == 2 ? _showGoalForm() : _showTxForm(),
        backgroundColor: kNavy,
        elevation: 4,
        child: const Icon(Icons.add_rounded, color: Colors.white, size: 26),
      ) : null,
      bottomNavigationBar: _BottomNav(index: _index, onTap: (i) => setState(() => _index = i)),
    );
  }
}

// ── Bottom Navigation ─────────────────────────────────────────────────────────

class _BottomNav extends StatelessWidget {
  final int index;
  final void Function(int) onTap;
  const _BottomNav({required this.index, required this.onTap});

  @override
  Widget build(BuildContext context) {
    const items = [
      {'icon': Icons.home_rounded,                   'label': 'Inicio'},
      {'icon': Icons.receipt_long_rounded,           'label': 'Registros'},
      {'icon': Icons.savings_rounded,                'label': 'Ahorro'},
      {'icon': Icons.person_rounded,                 'label': 'Perfil'},
    ];
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: kBorder, width: 1)),
        boxShadow: const [BoxShadow(color: Color(0x0A000000), blurRadius: 20, offset: Offset(0, -4))],
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: List.generate(items.length, (i) {
              final sel = index == i;
              return GestureDetector(
                onTap: () => onTap(i),
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: sel ? kNavy : Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(items[i]['icon'] as IconData, color: sel ? Colors.white : kText3, size: 22),
                    if (sel) ...[
                      const SizedBox(width: 6),
                      Text(items[i]['label'] as String, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
                    ],
                  ]),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}

// ── Home Page ─────────────────────────────────────────────────────────────────

class _HomePage extends StatelessWidget {
  final List<Transaction> txs;
  final List<SavingsGoal> goals;
  final double income, expense;
  final VoidCallback onAdd;
  const _HomePage({required this.txs, required this.goals, required this.income, required this.expense, required this.onAdd});

  double get _balance  => income - expense;
  bool   get _positive => _balance >= 0;
  bool   get _warn     => income > 0 && expense / income > 0.8;

  @override
  Widget build(BuildContext context) {
    final recent      = txs.take(5).toList();
    final hasExpenses = txs.any((t) => !t.isIncome);
    return Scaffold(
      backgroundColor: kBg,
      body: SafeArea(
        child: Column(children: [
          // App bar
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Row(children: [
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('SmartBudget', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: kNavy, letterSpacing: -0.5)),
                Text('Gestiona tus finanzas', style: TextStyle(fontSize: 12, color: kText2.withValues(alpha: 0.8))),
              ]),
              const Spacer(),
              _IconBtn(icon: Icons.notifications_outlined, onTap: () {}),
            ]),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                // Hero card
                _HeroCard(balance: _balance, income: income, expense: expense, positive: _positive),
                if (_warn) ...[const SizedBox(height: 16), const _WarningBanner()],
                // Spending chart
                if (hasExpenses) ...[
                  const SizedBox(height: 24),
                  _SectionTitle('Gastos por categoría'),
                  const SizedBox(height: 12),
                  _DonutCard(txs: txs),
                ],
                // Savings
                if (goals.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  _SectionTitle('Metas de ahorro'),
                  const SizedBox(height: 12),
                  _SavingsPreview(goals: goals),
                ],
                // Recent
                if (recent.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  _SectionTitle('Últimos movimientos'),
                  const SizedBox(height: 12),
                  _RecentCard(txs: recent),
                ],
                // Empty state
                if (txs.isEmpty && goals.isEmpty) ...[const SizedBox(height: 32), _EmptyHome(onAdd: onAdd)],
                const SizedBox(height: 80),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

// ── Hero Balance Card ─────────────────────────────────────────────────────────

class _HeroCard extends StatelessWidget {
  final double balance, income, expense;
  final bool positive;
  const _HeroCard({required this.balance, required this.income, required this.expense, required this.positive});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [kNavy, kNavy2], begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: kNavy.withValues(alpha: 0.4), blurRadius: 28, offset: const Offset(0, 12))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text('Balance total', style: TextStyle(color: Color(0xAAFFFFFF), fontSize: 13, fontWeight: FontWeight.w500, letterSpacing: 0.3)),
          const Spacer(),
          _HeroBadge(positive: positive),
        ]),
        const SizedBox(height: 8),
        Text(
          _fmtMoney(balance),
          style: const TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w800, letterSpacing: -1.5),
        ),
        const SizedBox(height: 24),
        Row(children: [
          Expanded(child: _HeroStat('Ingresos',  income,  Icons.arrow_downward_rounded, kGold)),
          const SizedBox(width: 12),
          Expanded(child: _HeroStat('Gastos',    expense, Icons.arrow_upward_rounded,   Colors.white)),
        ]),
      ]),
    );
  }
}

class _HeroBadge extends StatelessWidget {
  final bool positive;
  const _HeroBadge({required this.positive});
  @override
  Widget build(BuildContext context) {
    final color = positive ? kGold : kRed;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(positive ? Icons.trending_up_rounded : Icons.trending_down_rounded, size: 13, color: color),
        const SizedBox(width: 4),
        Text(positive ? 'Positivo' : 'Negativo', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
      ]),
    );
  }
}

class _HeroStat extends StatelessWidget {
  final String label;
  final double amount;
  final IconData icon;
  final Color color;
  const _HeroStat(this.label, this.amount, this.icon, this.color);
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Row(children: [
        Container(
          width: 30, height: 30,
          decoration: BoxDecoration(color: color.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(9)),
          child: Icon(icon, color: color, size: 14),
        ),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(color: Colors.white.withValues(alpha: 0.55), fontSize: 11)),
          const SizedBox(height: 1),
          Text(_fmtMoney(amount, compact: true), style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.bold)),
        ])),
      ]),
    );
  }
}

// ── Warning Banner ────────────────────────────────────────────────────────────

class _WarningBanner extends StatelessWidget {
  const _WarningBanner();
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Row(children: [
        Container(
          width: 36, height: 36,
          decoration: const BoxDecoration(color: Color(0xFFFEF3C7), shape: BoxShape.circle),
          child: const Icon(Icons.warning_amber_rounded, color: Color(0xFFD97706), size: 18),
        ),
        const SizedBox(width: 12),
        const Expanded(child: Text('¡Atención! Has usado más del 80% de tus ingresos.', style: TextStyle(fontSize: 13, color: Color(0xFF92400E), fontWeight: FontWeight.w500))),
      ]),
    );
  }
}

// ── Donut Chart ───────────────────────────────────────────────────────────────

class _DonutCard extends StatelessWidget {
  final List<Transaction> txs;
  const _DonutCard({required this.txs});

  @override
  Widget build(BuildContext context) {
    final Map<String, _Seg> map = {};
    for (final t in txs.where((t) => !t.isIncome)) {
      map[t.category] = _Seg(t.category, (map[t.category]?.amt ?? 0) + t.amount, t.color);
    }
    final segs  = map.values.toList()..sort((a, b) => b.amt.compareTo(a.amt));
    final total = segs.fold(0.0, (s, d) => s + d.amt);
    if (segs.isEmpty) return const SizedBox.shrink();

    return _SCard(
      child: SizedBox(
        height: 148,
        child: Row(children: [
          // Donut with center label
          SizedBox(
            width: 148,
            child: Stack(alignment: Alignment.center, children: [
              CustomPaint(painter: _DonutPainter(segs), child: const SizedBox.expand()),
              Column(mainAxisSize: MainAxisSize.min, children: [
                Text('Total', style: TextStyle(fontSize: 10, color: kText2, fontWeight: FontWeight.w500)),
                const SizedBox(height: 2),
                Text(_fmtMoney(total, compact: true), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: kNavy)),
              ]),
            ]),
          ),
          const SizedBox(width: 16),
          // Legend
          Expanded(child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: segs.take(4).map((s) {
              final pct = total > 0 ? (s.amt / total * 100).toStringAsFixed(0) : '0';
              return Padding(
                padding: const EdgeInsets.only(bottom: 11),
                child: Row(children: [
                  Container(width: 9, height: 9, decoration: BoxDecoration(color: s.color, borderRadius: BorderRadius.circular(3))),
                  const SizedBox(width: 8),
                  Expanded(child: Text(s.label, style: const TextStyle(fontSize: 12, color: kNavy, fontWeight: FontWeight.w500), overflow: TextOverflow.ellipsis)),
                  Text('$pct%', style: TextStyle(fontSize: 11, color: kText2, fontWeight: FontWeight.w600)),
                ]),
              );
            }).toList(),
          )),
        ]),
      ),
    );
  }
}

class _Seg {
  final String label;
  double amt;
  final Color color;
  _Seg(this.label, this.amt, this.color);
}

class _DonutPainter extends CustomPainter {
  final List<_Seg> segs;
  _DonutPainter(this.segs);

  @override
  void paint(Canvas canvas, Size size) {
    final total = segs.fold(0.0, (s, d) => s + d.amt);
    if (total == 0) return;
    final c  = Offset(size.width / 2, size.height / 2);
    final r  = min(size.width, size.height) / 2 - 4;
    final sw = r * 0.42;
    var start = -pi / 2;
    for (final s in segs) {
      final sweep = (s.amt / total) * 2 * pi;
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r - sw / 2),
        start, sweep - 0.05, false,
        Paint()..color = s.color..style = PaintingStyle.stroke..strokeWidth = sw..strokeCap = StrokeCap.butt,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter o) => o.segs != segs;
}

// ── Savings Preview ───────────────────────────────────────────────────────────

class _SavingsPreview extends StatelessWidget {
  final List<SavingsGoal> goals;
  const _SavingsPreview({required this.goals});

  @override
  Widget build(BuildContext context) {
    return _SCard(
      child: Column(children: goals.take(3).map((g) {
        final pct = (g.current / g.target).clamp(0.0, 1.0);
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(width: 8, height: 8, decoration: BoxDecoration(color: g.color, shape: BoxShape.circle)),
              const SizedBox(width: 8),
              Expanded(child: Text(g.title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: kNavy))),
              Text(_fmtMoney(g.current, compact: true), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kNavy)),
              Text(' / ${_fmtMoney(g.target, compact: true)}', style: TextStyle(fontSize: 12, color: kText2)),
            ]),
            const SizedBox(height: 8),
            Stack(children: [
              Container(height: 6, decoration: BoxDecoration(color: kBorder, borderRadius: BorderRadius.circular(3))),
              FractionallySizedBox(
                widthFactor: pct,
                child: Container(height: 6, decoration: BoxDecoration(color: g.color, borderRadius: BorderRadius.circular(3))),
              ),
            ]),
          ]),
        );
      }).toList()),
    );
  }
}

// ── Recent Transactions ───────────────────────────────────────────────────────

class _RecentCard extends StatelessWidget {
  final List<Transaction> txs;
  const _RecentCard({required this.txs});

  @override
  Widget build(BuildContext context) {
    return _SCard(
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Column(children: List.generate(txs.length, (i) {
          final t       = txs[i];
          final isLast  = i == txs.length - 1;
          return Column(children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
              child: Row(children: [
                Container(
                  width: 42, height: 42,
                  decoration: BoxDecoration(color: t.color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(13)),
                  child: Icon(t.icon, color: t.color, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t.title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: kNavy), overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Text('${t.date.day} ${_kMonths[t.date.month - 1]} · ${t.category}', style: TextStyle(fontSize: 11, color: kText2)),
                ])),
                Text(
                  _fmtMoney(t.amount, showSign: true, compact: false),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: t.isIncome ? kGold : kRed),
                ),
              ]),
            ),
            if (!isLast) Divider(height: 1, indent: 72, color: kBorder),
          ]);
        })),
      ),
    );
  }
}

// ── Empty Home ────────────────────────────────────────────────────────────────

class _EmptyHome extends StatelessWidget {
  final VoidCallback onAdd;
  const _EmptyHome({required this.onAdd});

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Container(
        width: 88, height: 88,
        decoration: BoxDecoration(color: kNavy.withValues(alpha: 0.06), shape: BoxShape.circle),
        child: Icon(Icons.account_balance_wallet_outlined, size: 40, color: kNavy.withValues(alpha: 0.4)),
      ),
      const SizedBox(height: 20),
      const Text('Todo listo para empezar', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: kNavy)),
      const SizedBox(height: 8),
      Text('Registra tu primer ingreso o gasto\ny aquí verás tu resumen financiero.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: kText2, height: 1.6)),
      const SizedBox(height: 24),
      GestureDetector(
        onTap: onAdd,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
          decoration: BoxDecoration(color: kNavy, borderRadius: BorderRadius.circular(16)),
          child: const Text('Agregar primer registro', style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
        ),
      ),
    ]);
  }
}

// ── Section Title ─────────────────────────────────────────────────────────────

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);
  @override
  Widget build(BuildContext context) {
    return Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kNavy, letterSpacing: -0.2));
  }
}

// ── Registros Page ────────────────────────────────────────────────────────────

class _GastosPage extends StatefulWidget {
  final List<Transaction> txs;
  final void Function(Transaction) onEdit;
  final void Function(String) onDel;
  const _GastosPage({required this.txs, required this.onEdit, required this.onDel});

  @override
  State<_GastosPage> createState() => _GastosPageState();
}

class _GastosPageState extends State<_GastosPage> {
  String _q = '', _f = 'Todos';

  List<Transaction> get _list {
    final r = widget.txs.where((t) {
      final mq = t.title.toLowerCase().contains(_q.toLowerCase()) || t.category.toLowerCase().contains(_q.toLowerCase());
      final mf = _f == 'Todos' || (_f == 'Ingresos' && t.isIncome) || (_f == 'Gastos' && !t.isIncome);
      return mq && mf;
    }).toList();
    r.sort((a, b) => b.date.compareTo(a.date));
    return r;
  }

  double get _total => _list.fold(0.0, (s, t) => s + (t.isIncome ? t.amount : -t.amount));

  String _dateLabel(DateTime d) {
    final now   = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final txDay = DateTime(d.year, d.month, d.day);
    final diff  = today.difference(txDay).inDays;
    if (diff == 0) return 'Hoy';
    if (diff == 1) return 'Ayer';
    if (diff < 7)  return 'Esta semana';
    return '${d.day} ${_kMonths[d.month - 1]} ${d.year}';
  }

  List<Widget> _buildGrouped(List<Transaction> list) {
    final out = <Widget>[];
    String? lastLbl;
    for (final t in list) {
      final lbl = _dateLabel(t.date);
      if (lbl != lastLbl) {
        lastLbl = lbl;
        out.add(Padding(
          padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
          child: Text(lbl, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kText2, letterSpacing: 0.3)),
        ));
      }
      out.add(_TxCard(tx: t, onTap: () => widget.onEdit(t), onDel: () => _confirm(context, t.id)));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    return Scaffold(
      backgroundColor: kBg,
      body: Column(children: [
        // Header
        Container(
          color: Colors.white,
          child: SafeArea(bottom: false, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: const Text('Mis Registros', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: kNavy, letterSpacing: -0.5)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
              child: TextField(
                onChanged: (v) => setState(() => _q = v),
                style: const TextStyle(fontSize: 14, color: kNavy),
                decoration: InputDecoration(
                  hintText: 'Buscar por nombre o categoría…',
                  hintStyle: TextStyle(color: kText3),
                  prefixIcon: Icon(Icons.search_rounded, color: kText3, size: 20),
                  filled: true, fillColor: kBg,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                ),
              ),
            ),
          ])),
        ),
        // Filter chips
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(20, 0, 0, 14),
          child: Row(children: ['Todos', 'Ingresos', 'Gastos'].map((f) {
            final sel = _f == f;
            return GestureDetector(
              onTap: () => setState(() => _f = f),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                decoration: BoxDecoration(
                  color: sel ? kNavy : kBg,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: sel ? kNavy : kBorder),
                ),
                child: Text(f, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: sel ? Colors.white : kText2)),
              ),
            );
          }).toList()),
        ),
        // Summary row
        if (list.isNotEmpty) Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: kBg, borderRadius: BorderRadius.circular(8)),
              child: Text('${list.length} registro${list.length > 1 ? 's' : ''}', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: kText2)),
            ),
            const Spacer(),
            Text(
              _fmtMoney(_total, showSign: true),
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _total >= 0 ? kGold : kRed),
            ),
          ]),
        ),
        Divider(height: 1, color: kBorder),
        // List
        Expanded(
          child: list.isEmpty
              ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(widget.txs.isEmpty ? Icons.receipt_long_outlined : Icons.search_off_rounded, size: 52, color: kText3),
                  const SizedBox(height: 12),
                  Text(widget.txs.isEmpty ? 'Sin registros aún' : 'Sin resultados', style: TextStyle(color: kText3, fontSize: 15, fontWeight: FontWeight.w500)),
                ]))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 80),
                  children: _buildGrouped(list),
                ),
        ),
      ]),
    );
  }

  void _confirm(BuildContext ctx, String id) => showDialog(
    context: ctx,
    builder: (_) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text('Eliminar registro', style: TextStyle(fontWeight: FontWeight.bold, color: kNavy)),
      content: Text('¿Deseas eliminar este registro?', style: TextStyle(color: kText2)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Cancelar', style: TextStyle(color: kText2))),
        TextButton(onPressed: () { Navigator.pop(ctx); widget.onDel(id); }, child: const Text('Eliminar', style: TextStyle(color: kRed, fontWeight: FontWeight.bold))),
      ],
    ),
  );
}

// ── Ahorro Page ───────────────────────────────────────────────────────────────

class _AhorroPage extends StatelessWidget {
  final List<SavingsGoal> goals;
  final VoidCallback onAdd;
  final void Function(SavingsGoal) onEdit;
  final void Function(String) onDel;
  const _AhorroPage({required this.goals, required this.onAdd, required this.onEdit, required this.onDel});

  @override
  Widget build(BuildContext context) {
    final totalSaved  = goals.fold(0.0, (s, g) => s + g.current);
    final totalTarget = goals.fold(0.0, (s, g) => s + g.target);
    final pct         = totalTarget > 0 ? (totalSaved / totalTarget).clamp(0.0, 1.0) : 0.0;

    return Scaffold(
      backgroundColor: kBg,
      body: Column(children: [
        Container(
          color: Colors.white,
          child: SafeArea(bottom: false, child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: const Text('Metas de Ahorro', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: kNavy, letterSpacing: -0.5)),
          )),
        ),
        Divider(height: 1, color: kBorder),
        Expanded(
          child: goals.isEmpty
              ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.savings_outlined, size: 60, color: kText3),
                  const SizedBox(height: 16),
                  const Text('Sin metas aún', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kNavy)),
                  const SizedBox(height: 6),
                  Text('Toca + para crear tu primera meta', style: TextStyle(fontSize: 13, color: kText2)),
                ]))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 80),
                  children: [
                    // Summary card
                    _SCard(
                      child: Column(children: [
                        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('Total ahorrado', style: TextStyle(fontSize: 12, color: kText2)),
                            const SizedBox(height: 4),
                            Text(_fmtMoney(totalSaved), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: kNavy)),
                          ]),
                          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                            Text('Objetivo total', style: TextStyle(fontSize: 12, color: kText2)),
                            const SizedBox(height: 4),
                            Text(_fmtMoney(totalTarget), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kText2)),
                          ]),
                        ]),
                        const SizedBox(height: 14),
                        Stack(children: [
                          Container(height: 8, decoration: BoxDecoration(color: kBorder, borderRadius: BorderRadius.circular(4))),
                          FractionallySizedBox(
                            widthFactor: pct,
                            child: Container(height: 8, decoration: BoxDecoration(color: kGold, borderRadius: BorderRadius.circular(4))),
                          ),
                        ]),
                        const SizedBox(height: 8),
                        Align(alignment: Alignment.centerRight, child: Text('${(pct * 100).toStringAsFixed(0)}% alcanzado', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: kGold))),
                      ]),
                    ),
                    const SizedBox(height: 16),
                    ...goals.map((g) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _GoalCard(goal: g, onEdit: () => onEdit(g), onDel: () => onDel(g.id)),
                    )),
                  ],
                ),
        ),
      ]),
    );
  }
}

class _GoalCard extends StatelessWidget {
  final SavingsGoal goal;
  final VoidCallback onEdit, onDel;
  const _GoalCard({required this.goal, required this.onEdit, required this.onDel});

  @override
  Widget build(BuildContext context) {
    final pct = (goal.current / goal.target).clamp(0.0, 1.0);
    return _SCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 44, height: 44,
            decoration: BoxDecoration(color: goal.color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
            child: Icon(Icons.savings_rounded, color: goal.color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(goal.title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kNavy)),
            Text('Faltan ${_fmtMoney(goal.target - goal.current)}', style: TextStyle(fontSize: 12, color: kText2)),
          ])),
          GestureDetector(onTap: onEdit, child: Padding(padding: const EdgeInsets.all(4), child: Icon(Icons.edit_outlined, size: 18, color: kText3))),
          const SizedBox(width: 4),
          GestureDetector(onTap: onDel,  child: Padding(padding: const EdgeInsets.all(4), child: Icon(Icons.delete_outline_rounded, size: 18, color: kText3))),
        ]),
        const SizedBox(height: 16),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(_fmtMoney(goal.current), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kNavy)),
          Text('${(pct * 100).toStringAsFixed(0)}%', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: goal.color)),
        ]),
        const SizedBox(height: 8),
        Stack(children: [
          Container(height: 8, decoration: BoxDecoration(color: kBorder, borderRadius: BorderRadius.circular(4))),
          FractionallySizedBox(
            widthFactor: pct,
            child: Container(height: 8, decoration: BoxDecoration(color: goal.color, borderRadius: BorderRadius.circular(4), boxShadow: [BoxShadow(color: goal.color.withValues(alpha: 0.4), blurRadius: 4, offset: const Offset(0, 2))])),
          ),
        ]),
        const SizedBox(height: 6),
        Text('Objetivo: ${_fmtMoney(goal.target)}', style: TextStyle(fontSize: 11, color: kText2)),
      ]),
    );
  }
}

// ── Perfil Page ───────────────────────────────────────────────────────────────

class _MasPage extends StatelessWidget {
  final List<Transaction> txs;
  final List<SavingsGoal> goals;
  const _MasPage({required this.txs, required this.goals});

  @override
  Widget build(BuildContext context) {
    final income     = txs.where((t) =>  t.isIncome).fold(0.0, (s, t) => s + t.amount);
    final expense    = txs.where((t) => !t.isIncome).fold(0.0, (s, t) => s + t.amount);
    final expTxs     = txs.where((t) => !t.isIncome).toList();
    final avgExp     = expTxs.isNotEmpty ? expense / expTxs.length : 0.0;
    final pctUsed    = income > 0 ? (expense / income).clamp(0.0, 1.0) : 0.0;

    // Category totals
    final Map<String, double> catMap    = {};
    final Map<String, Color>  catColors = {};
    for (final t in expTxs) {
      catMap[t.category]    = (catMap[t.category] ?? 0) + t.amount;
      catColors[t.category] = t.color;
    }
    final topCats = (catMap.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(4).toList();

    return Scaffold(
      backgroundColor: kBg,
      body: SingleChildScrollView(child: Column(children: [
        // Gradient header
        Container(
          decoration: const BoxDecoration(gradient: LinearGradient(colors: [kNavy, kNavy2], begin: Alignment.topLeft, end: Alignment.bottomRight)),
          child: SafeArea(bottom: false, child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
            child: Column(children: [
              Container(
                width: 70, height: 70,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), shape: BoxShape.circle, border: Border.all(color: Colors.white.withValues(alpha: 0.25), width: 2)),
                child: const Center(child: Text('SB', style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: 1))),
              ),
              const SizedBox(height: 12),
              const Text('SmartBudget', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text('${txs.length} registros · ${goals.length} metas de ahorro', style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 13)),
            ]),
          )),
        ),

        Padding(padding: const EdgeInsets.all(20), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

          // Stats grid
          const _SectionTitle('Resumen financiero'),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _ProfileStat('Ingresos', _fmtMoney(income, compact: true), Icons.trending_up_rounded, kGold)),
            const SizedBox(width: 12),
            Expanded(child: _ProfileStat('Gastos', _fmtMoney(expense, compact: true), Icons.trending_down_rounded, kRed)),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _ProfileStat('Prom. gasto', _fmtMoney(avgExp, compact: true), Icons.calculate_outlined, const Color(0xFF8B5CF6))),
            const SizedBox(width: 12),
            Expanded(child: _ProfileStat('Registros', '${txs.length}', Icons.receipt_long_outlined, kNavy)),
          ]),

          // Income vs expense bar
          if (income > 0 || expense > 0) ...[
            const SizedBox(height: 24),
            _SCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                const Text('Ingresos vs Gastos', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kNavy)),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: (pctUsed > 0.8 ? kRed : kGold).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                  child: Text('${(pctUsed * 100).toStringAsFixed(0)}% usado', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: pctUsed > 0.8 ? kRed : kGold)),
                ),
              ]),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(value: pctUsed, minHeight: 10, backgroundColor: kBorder, valueColor: AlwaysStoppedAnimation(pctUsed > 0.8 ? kRed : kGold)),
              ),
              const SizedBox(height: 10),
              Row(children: [
                _dot(kGold), const SizedBox(width: 4), Text('Ingresos ${_fmtMoney(income, compact: true)}', style: TextStyle(fontSize: 11, color: kText2)),
                const SizedBox(width: 14),
                _dot(kRed),  const SizedBox(width: 4), Text('Gastos ${_fmtMoney(expense, compact: true)}', style: TextStyle(fontSize: 11, color: kText2)),
              ]),
            ])),
          ],

          // Category breakdown
          if (topCats.isNotEmpty) ...[
            const SizedBox(height: 24),
            const _SectionTitle('Top categorías'),
            const SizedBox(height: 12),
            _SCard(child: Column(children: List.generate(topCats.length, (i) {
              final e   = topCats[i];
              final pct = expense > 0 ? e.value / expense : 0.0;
              final col = catColors[e.key] ?? kText2;
              return Padding(
                padding: EdgeInsets.only(bottom: i < topCats.length - 1 ? 16 : 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Container(width: 10, height: 10, decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(3))),
                    const SizedBox(width: 8),
                    Expanded(child: Text(e.key, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: kNavy))),
                    Text(_fmtMoney(e.value, compact: true), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kNavy)),
                    const SizedBox(width: 8),
                    SizedBox(width: 34, child: Text('${(pct * 100).toStringAsFixed(0)}%', textAlign: TextAlign.end, style: TextStyle(fontSize: 11, color: kText2))),
                  ]),
                  const SizedBox(height: 8),
                  Stack(children: [
                    Container(height: 5, decoration: BoxDecoration(color: kBorder, borderRadius: BorderRadius.circular(3))),
                    FractionallySizedBox(
                      widthFactor: pct,
                      child: Container(height: 5, decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(3))),
                    ),
                  ]),
                  if (i < topCats.length - 1) ...[const SizedBox(height: 16), Divider(height: 1, color: kBorder)],
                ]),
              );
            }))),
          ],

          // Settings
          const SizedBox(height: 24),
          const _SectionTitle('Configuración'),
          const SizedBox(height: 12),
          _SCard(
            padding: EdgeInsets.zero,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Column(children: [
                _SettingItem(Icons.palette_outlined,       'Apariencia',              const Color(0xFF8B5CF6), isFirst: true),
                Divider(height: 1, indent: 58, color: kBorder),
                _SettingItem(Icons.notifications_outlined, 'Notificaciones',          const Color(0xFFF59E0B)),
                Divider(height: 1, indent: 58, color: kBorder),
                _SettingItem(Icons.shield_outlined,        'Privacidad y seguridad',  kGold),
                Divider(height: 1, indent: 58, color: kBorder),
                _SettingItem(Icons.help_outline_rounded,   'Centro de ayuda',         kNavy, isLast: true),
              ]),
            ),
          ),

          const SizedBox(height: 80),
        ])),
      ])),
    );
  }

  Widget _dot(Color c) => Container(width: 8, height: 8, decoration: BoxDecoration(color: c, shape: BoxShape.circle));
}

class _ProfileStat extends StatelessWidget {
  final String label, value;
  final IconData icon;
  final Color color;
  const _ProfileStat(this.label, this.value, this.icon, this.color);

  @override
  Widget build(BuildContext context) {
    return _SCard(
      padding: const EdgeInsets.all(16),
      child: Row(children: [
        Container(
          width: 40, height: 40,
          decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(13)),
          child: Icon(icon, color: color, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(fontSize: 11, color: kText2)),
          const SizedBox(height: 3),
          Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: kNavy)),
        ])),
      ]),
    );
  }
}

class _SettingItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final bool isFirst, isLast;
  const _SettingItem(this.icon, this.label, this.color, {this.isFirst = false, this.isLast = false});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      child: InkWell(
        onTap: () {},
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Row(children: [
            Container(
              width: 38, height: 38,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: color, size: 18),
            ),
            const SizedBox(width: 14),
            Expanded(child: Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: kNavy))),
            Icon(Icons.arrow_forward_ios_rounded, size: 13, color: kText3),
          ]),
        ),
      ),
    );
  }
}

// ── Transaction Card ──────────────────────────────────────────────────────────

class _TxCard extends StatelessWidget {
  final Transaction tx;
  final VoidCallback? onTap, onDel;
  const _TxCard({required this.tx, this.onTap, this.onDel});

  @override
  Widget build(BuildContext context) {
    final isInc = tx.isIncome;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: kShadow),
        child: Row(children: [
          Container(
            width: 46, height: 46,
            decoration: BoxDecoration(color: tx.color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
            child: Icon(tx.icon, color: tx.color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tx.title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: kNavy), overflow: TextOverflow.ellipsis),
            const SizedBox(height: 3),
            Row(children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(color: tx.color.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(6)),
                child: Text(tx.category, style: TextStyle(fontSize: 10, color: tx.color, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(width: 6),
              Text('${tx.date.day} ${_kMonths[tx.date.month - 1]}', style: TextStyle(fontSize: 11, color: kText2)),
            ]),
          ])),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(_fmtMoney(tx.amount, showSign: true), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: isInc ? kGold : kRed)),
            if (onDel != null) ...[
              const SizedBox(height: 5),
              GestureDetector(onTap: onDel, child: Icon(Icons.delete_outline_rounded, size: 16, color: kText3)),
            ],
          ]),
        ]),
      ),
    );
  }
}

// ── Transaction Form ──────────────────────────────────────────────────────────

class _TxForm extends StatefulWidget {
  final Transaction? existing;
  final void Function(Transaction) onSave;
  const _TxForm({this.existing, required this.onSave});

  @override
  State<_TxForm> createState() => _TxFormState();
}

class _TxFormState extends State<_TxForm> {
  late final TextEditingController _title, _amount;
  late bool _isIncome;
  late int  _cat;
  late DateTime _date;

  @override
  void initState() {
    super.initState();
    final e   = widget.existing;
    _title    = TextEditingController(text: e?.title ?? '');
    _amount   = TextEditingController(text: e != null ? e.amount.toStringAsFixed(2) : '');
    _isIncome = e?.isIncome ?? false;
    _cat      = e != null ? kCategories.indexWhere((c) => c['label'] == e.category).clamp(0, 7) : 0;
    _date     = e?.date ?? DateTime.now();
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context, initialDate: _date,
      firstDate: DateTime(2020), lastDate: DateTime.now(),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(colorScheme: const ColorScheme.light(primary: kNavy, onPrimary: Colors.white)),
        child: child!,
      ),
    );
    if (d != null && mounted) setState(() => _date = d);
  }

  void _save() {
    final t = _title.text.trim();
    final a = double.tryParse(_amount.text.trim());
    if (t.isEmpty || a == null || a <= 0) return;
    final cat = kCategories[_cat];
    widget.onSave(Transaction(
      id: widget.existing?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
      title: t, amount: a, isIncome: _isIncome,
      icon: cat['icon'] as IconData, color: cat['color'] as Color,
      category: cat['label'] as String, date: _date,
    ));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: kBorder, borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 20),
            Text(widget.existing != null ? 'Editar registro' : 'Nuevo registro', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: kNavy)),
            const SizedBox(height: 20),
            // Toggle
            Container(
              decoration: BoxDecoration(color: kBg, borderRadius: BorderRadius.circular(14)),
              padding: const EdgeInsets.all(4),
              child: Row(children: [
                Expanded(child: _Toggle(label: 'Gasto',   active: !_isIncome, color: kRed,  onTap: () => setState(() => _isIncome = false))),
                Expanded(child: _Toggle(label: 'Ingreso', active:  _isIncome, color: kGold, onTap: () => setState(() => _isIncome = true))),
              ]),
            ),
            const SizedBox(height: 16),
            _F(ctrl: _title,  hint: 'Descripción',        icon: Icons.notes_rounded),
            const SizedBox(height: 12),
            _F(ctrl: _amount, hint: 'Monto (ej: 50000)',  icon: Icons.attach_money_rounded, num: true),
            const SizedBox(height: 12),
            GestureDetector(
              onTap: _pickDate,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                decoration: BoxDecoration(color: kBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: kBorder)),
                child: Row(children: [
                  const Icon(Icons.calendar_today_rounded, color: kNavy, size: 18),
                  const SizedBox(width: 12),
                  Text('${_date.day} ${_kMonths[_date.month - 1]} ${_date.year}', style: const TextStyle(fontSize: 14, color: kNavy)),
                  const Spacer(),
                  Icon(Icons.chevron_right_rounded, color: kText3, size: 18),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            Text('Categoría', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: kText2)),
            const SizedBox(height: 10),
            SizedBox(
              height: 82,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: kCategories.length,
                itemBuilder: (_, i) {
                  final cat   = kCategories[i];
                  final sel   = _cat == i;
                  final color = cat['color'] as Color;
                  return GestureDetector(
                    onTap: () => setState(() => _cat = i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      margin: const EdgeInsets.only(right: 10),
                      width: 68,
                      decoration: BoxDecoration(
                        color: sel ? color.withValues(alpha: 0.1) : kBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: sel ? color : kBorder, width: sel ? 1.5 : 1),
                      ),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(cat['icon'] as IconData, color: color, size: 22),
                        const SizedBox(height: 4),
                        Text(cat['label'] as String, style: TextStyle(fontSize: 10, color: color, fontWeight: FontWeight.w600), textAlign: TextAlign.center),
                      ]),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: kNavy, elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                child: Text(widget.existing != null ? 'Guardar cambios' : 'Agregar registro', style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

// ── Goal Form ─────────────────────────────────────────────────────────────────

class _GoalForm extends StatefulWidget {
  final SavingsGoal? existing;
  final void Function(SavingsGoal) onSave;
  const _GoalForm({this.existing, required this.onSave});

  @override
  State<_GoalForm> createState() => _GoalFormState();
}

class _GoalFormState extends State<_GoalForm> {
  late final TextEditingController _title, _current, _target;
  int _ci = 0;

  @override
  void initState() {
    super.initState();
    final e   = widget.existing;
    _title    = TextEditingController(text: e?.title ?? '');
    _current  = TextEditingController(text: e != null ? e.current.toStringAsFixed(0) : '0');
    _target   = TextEditingController(text: e != null ? e.target.toStringAsFixed(0)  : '');
    if (e != null) _ci = kGoalColors.indexWhere((c) => c.toARGB32() == e.color.toARGB32()).clamp(0, kGoalColors.length - 1);
  }

  void _save() {
    final t   = _title.text.trim();
    final cur = double.tryParse(_current.text.trim()) ?? 0;
    final tgt = double.tryParse(_target.text.trim());
    if (t.isEmpty || tgt == null || tgt <= 0) return;
    widget.onSave(SavingsGoal(id: widget.existing?.id ?? DateTime.now().millisecondsSinceEpoch.toString(), title: t, current: cur, target: tgt, color: kGoalColors[_ci]));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: kBorder, borderRadius: BorderRadius.circular(2)))),
          const SizedBox(height: 20),
          Text(widget.existing != null ? 'Editar meta' : 'Nueva meta de ahorro', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: kNavy)),
          const SizedBox(height: 20),
          _F(ctrl: _title,   hint: 'Nombre de la meta',     icon: Icons.flag_rounded),
          const SizedBox(height: 12),
          _F(ctrl: _current, hint: 'Monto actual ahorrado', icon: Icons.account_balance_wallet_outlined, num: true),
          const SizedBox(height: 12),
          _F(ctrl: _target,  hint: 'Monto objetivo',        icon: Icons.track_changes_rounded, num: true),
          const SizedBox(height: 16),
          Text('Color', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: kText2)),
          const SizedBox(height: 10),
          Row(children: List.generate(kGoalColors.length, (i) => GestureDetector(
            onTap: () => setState(() => _ci = i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              margin: const EdgeInsets.only(right: 10),
              width: 32, height: 32,
              decoration: BoxDecoration(
                color: kGoalColors[i], shape: BoxShape.circle,
                border: _ci == i ? Border.all(color: kNavy, width: 2.5) : null,
                boxShadow: _ci == i ? [BoxShadow(color: kGoalColors[i].withValues(alpha: 0.45), blurRadius: 8)] : null,
              ),
            ),
          ))),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _save,
              style: ElevatedButton.styleFrom(backgroundColor: kNavy, elevation: 0, padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
              child: const Text('Guardar meta', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700)),
            ),
          ),
        ]),
      ),
    );
  }
}

// ── Shared Widgets ────────────────────────────────────────────────────────────

class _SCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const _SCard({required this.child, this.padding = const EdgeInsets.all(20)});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: kShadow,
        border: Border.all(color: kBorder.withValues(alpha: 0.6)),
      ),
      child: child,
    );
  }
}

class _Toggle extends StatelessWidget {
  final String label;
  final bool active;
  final Color color;
  final VoidCallback onTap;
  const _Toggle({required this.label, required this.active, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: active ? color : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          boxShadow: active ? [BoxShadow(color: color.withValues(alpha: 0.3), blurRadius: 8, offset: const Offset(0, 2))] : null,
        ),
        alignment: Alignment.center,
        child: Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: active ? Colors.white : kText2, fontSize: 14)),
      ),
    );
  }
}

class _F extends StatelessWidget {
  final TextEditingController ctrl;
  final String hint;
  final IconData icon;
  final bool num;
  const _F({required this.ctrl, required this.hint, required this.icon, this.num = false});

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: ctrl,
      keyboardType: num ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
      style: const TextStyle(fontSize: 14, color: kNavy),
      decoration: InputDecoration(
        hintText: hint, hintStyle: TextStyle(color: kText3),
        prefixIcon: Icon(icon, color: kNavy.withValues(alpha: 0.5), size: 20),
        filled: true, fillColor: kBg, contentPadding: const EdgeInsets.symmetric(vertical: 14),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: kBorder)),
        focusedBorder:  OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: kNavy, width: 1.5)),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}

class _IconBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _IconBtn({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 42, height: 42,
        decoration: BoxDecoration(color: kNavy.withValues(alpha: 0.06), borderRadius: BorderRadius.circular(14)),
        child: Icon(icon, color: kNavy, size: 22),
      ),
    );
  }
}
