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
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0D8A8C)), useMaterial3: true),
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

// ── Constants ─────────────────────────────────────────────────────────────────

const kTeal  = Color(0xFF0D8A8C);
const kGreen = Color(0xFF27AE60);
const kRed   = Color(0xFFE74C3C);
const kBg    = Color(0xFFF0F4F8);

const kCategories = [
  {'label': 'Hogar',      'icon': Icons.home_rounded,           'color': Color(0xFF3B82F6)},
  {'label': 'Comida',     'icon': Icons.restaurant_rounded,     'color': Color(0xFFF59E0B)},
  {'label': 'Transporte', 'icon': Icons.directions_car_rounded, 'color': Color(0xFFF43F5E)},
  {'label': 'Ocio',       'icon': Icons.movie_rounded,          'color': Color(0xFF8B5CF6)},
  {'label': 'Trabajo',    'icon': Icons.work_rounded,           'color': Color(0xFF10B981)},
  {'label': 'Salud',      'icon': Icons.favorite_rounded,       'color': Color(0xFFEC4899)},
  {'label': 'Compras',    'icon': Icons.shopping_bag_rounded,   'color': Color(0xFF06B6D4)},
  {'label': 'Otro',       'icon': Icons.category_rounded,       'color': Color(0xFF64748B)},
];

const kGoalColors = [
  Color(0xFF3B82F6), Color(0xFF10B981), Color(0xFF8B5CF6),
  Color(0xFFF59E0B), Color(0xFFEC4899), Color(0xFFF43F5E),
];

const _kMonths = ['Ene','Feb','Mar','Abr','May','Jun','Jul','Ago','Sep','Oct','Nov','Dic'];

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
    final txsRaw   = p.getString('txs');
    final goalsRaw = p.getString('goals');
    if (!mounted) return;
    setState(() {
      if (txsRaw != null) {
        try {
          _txs.addAll((jsonDecode(txsRaw) as List).map((e) => Transaction.fromJson(e as Map<String, dynamic>)));
        } catch (_) {}
      }
      if (goalsRaw != null) {
        try {
          _goals.addAll((jsonDecode(goalsRaw) as List).map((e) => SavingsGoal.fromJson(e as Map<String, dynamic>)));
        } catch (_) {}
      }
    });
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('txs',   jsonEncode(_txs.map((t)   => t.toJson()).toList()));
    await p.setString('goals', jsonEncode(_goals.map((g) => g.toJson()).toList()));
  }

  void _addTx(Transaction t)  { setState(() => _txs.insert(0, t)); _save(); }
  void _editTx(Transaction t) { setState(() { final i = _txs.indexWhere((x) => x.id == t.id);   if (i != -1) _txs[i] = t;   }); _save(); }
  void _delTx(String id)      { setState(() => _txs.removeWhere((t) => t.id == id));              _save(); }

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
        backgroundColor: kTeal,
        child: const Icon(Icons.add_rounded, color: Colors.white),
      ) : null,
      bottomNavigationBar: _BottomNav(index: _index, onTap: (i) => setState(() => _index = i)),
    );
  }
}

// ── Bottom Nav ────────────────────────────────────────────────────────────────

class _BottomNav extends StatelessWidget {
  final int index;
  final void Function(int) onTap;
  const _BottomNav({required this.index, required this.onTap});

  @override
  Widget build(BuildContext context) {
    const items = [
      {'icon': Icons.home_rounded,                    'label': 'Inicio'},
      {'icon': Icons.account_balance_wallet_rounded,  'label': 'Gastos'},
      {'icon': Icons.savings_rounded,                 'label': 'Ahorro'},
      {'icon': Icons.more_horiz_rounded,              'label': 'Más'},
    ];
    return Container(
      decoration: BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 16, offset: const Offset(0, -2))]),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: List.generate(items.length, (i) {
              final sel = index == i;
              return GestureDetector(
                onTap: () => onTap(i),
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(color: sel ? kTeal.withValues(alpha: 0.12) : Colors.transparent, borderRadius: BorderRadius.circular(16)),
                      child: Icon(items[i]['icon'] as IconData, color: sel ? kTeal : Colors.grey, size: 24),
                    ),
                    const SizedBox(height: 2),
                    Text(items[i]['label'] as String, style: TextStyle(fontSize: 11, color: sel ? kTeal : Colors.grey, fontWeight: sel ? FontWeight.w600 : FontWeight.normal)),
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

// ── Teal Header ───────────────────────────────────────────────────────────────

class _TealHeader extends StatelessWidget {
  final String title;
  final Widget? extra;
  const _TealHeader({required this.title, this.extra});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: kTeal,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              SizedBox(width: 28, height: 28, child: CustomPaint(painter: _MiniPie())),
              const SizedBox(width: 10),
              Text(title, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
              const Spacer(),
              Container(
                width: 36, height: 36,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(10)),
                child: const Icon(Icons.notifications_outlined, color: Colors.white, size: 20),
              ),
            ]),
            if (extra != null) ...[const SizedBox(height: 14), extra!],
          ]),
        ),
      ),
    );
  }
}

class _MiniPie extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2;
    final cols   = [const Color(0xFF3B82F6), const Color(0xFFF59E0B), const Color(0xFFF43F5E), const Color(0xFF8B5CF6)];
    final sweeps = [pi * 0.6, pi * 0.5, pi * 0.5, pi * 0.4];
    var start = -pi / 2;
    for (int i = 0; i < cols.length; i++) {
      canvas.drawArc(Rect.fromCircle(center: c, radius: r), start, sweeps[i], true, Paint()..color = cols[i]);
      start += sweeps[i];
    }
  }
  @override
  bool shouldRepaint(_MiniPie _) => false;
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
    final recent = txs.take(5).toList();
    return Scaffold(
      backgroundColor: kBg,
      body: Column(children: [
        _TealHeader(title: 'SmartBudget'),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              Row(children: [
                Expanded(child: _SummaryCard(label: 'Ingresos', amount: income, color: kGreen, icon: Icons.arrow_downward_rounded)),
                const SizedBox(width: 12),
                Expanded(child: _SummaryCard(label: 'Gastos',   amount: expense, color: kRed,   icon: Icons.arrow_upward_rounded)),
              ]),
              const SizedBox(height: 14),
              _BalanceCard(balance: _balance, positive: _positive),
              if (_warn)               ...[const SizedBox(height: 14), _WarningBanner()],
              if (txs.any((t) => !t.isIncome)) ...[const SizedBox(height: 14), _DonutCard(txs: txs)],
              if (goals.isNotEmpty)    ...[const SizedBox(height: 14), _SavingsCard(goals: goals)],
              if (recent.isNotEmpty)   ...[const SizedBox(height: 14), _RecentCard(txs: recent)],
              if (txs.isEmpty && goals.isEmpty) ...[const SizedBox(height: 14), _EmptyHome(onAdd: onAdd)],
              const SizedBox(height: 80),
            ]),
          ),
        ),
      ]),
    );
  }
}

// ── Summary Cards ─────────────────────────────────────────────────────────────

class _SummaryCard extends StatelessWidget {
  final String label;
  final double amount;
  final Color color;
  final IconData icon;
  const _SummaryCard({required this.label, required this.amount, required this.color, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 6))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, color: Colors.white.withValues(alpha: 0.85), size: 16),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 13, fontWeight: FontWeight.w500)),
        ]),
        const SizedBox(height: 8),
        Text('\$${_fmt(amount)}', style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold, letterSpacing: -0.5)),
      ]),
    );
  }

  String _fmt(double v) => v >= 1000 ? '${(v / 1000).toStringAsFixed(v % 1000 == 0 ? 0 : 1)}K' : v.toStringAsFixed(0);
}

// ── Balance Card ──────────────────────────────────────────────────────────────

class _BalanceCard extends StatelessWidget {
  final double balance;
  final bool positive;
  const _BalanceCard({required this.balance, required this.positive});

  @override
  Widget build(BuildContext context) {
    return _Card(
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Balance total', style: TextStyle(fontSize: 13, color: Color(0xFF64748B), fontWeight: FontWeight.w500)),
          const SizedBox(height: 6),
          Text(
            '\$${balance.abs().toStringAsFixed(0)}',
            style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: positive ? const Color(0xFF1E293B) : kRed, letterSpacing: -0.5),
          ),
        ]),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: positive ? const Color(0xFFDCFCE7) : const Color(0xFFFFEEEE),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(positive ? Icons.check_circle_rounded : Icons.warning_rounded, size: 14, color: positive ? const Color(0xFF16A34A) : kRed),
            const SizedBox(width: 4),
            Text(positive ? 'En Positivo' : 'En Negativo', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: positive ? const Color(0xFF16A34A) : kRed)),
          ]),
        ),
      ]),
    );
  }
}

// ── Warning Banner ────────────────────────────────────────────────────────────

class _WarningBanner extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFCD34D), width: 1.5),
      ),
      child: Row(children: [
        Container(
          width: 36, height: 36,
          decoration: BoxDecoration(color: const Color(0xFFFCD34D).withValues(alpha: 0.3), shape: BoxShape.circle),
          child: const Icon(Icons.warning_amber_rounded, color: Color(0xFFD97706), size: 20),
        ),
        const SizedBox(width: 12),
        const Expanded(child: Text('¡Cuidado! Estás cerca del límite de gasto mensual.', style: TextStyle(fontSize: 13, color: Color(0xFF92400E), fontWeight: FontWeight.w500))),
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
    final segs = map.values.toList()..sort((a, b) => b.amt.compareTo(a.amt));
    if (segs.isEmpty) return const SizedBox.shrink();

    return _Card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Gastos por categoría', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
        const SizedBox(height: 20),
        SizedBox(
          height: 160,
          child: Row(children: [
            Expanded(flex: 3, child: CustomPaint(painter: _DonutPainter(segs), child: const SizedBox.expand())),
            Expanded(
              flex: 3,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: segs.take(4).map((s) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(children: [
                    Container(width: 10, height: 10, decoration: BoxDecoration(color: s.color, borderRadius: BorderRadius.circular(3))),
                    const SizedBox(width: 6),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(s.label, style: const TextStyle(fontSize: 12, color: Color(0xFF475569)), overflow: TextOverflow.ellipsis),
                      Text('\$${s.amt.toStringAsFixed(0)}', style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
                    ])),
                  ]),
                )).toList(),
              ),
            ),
          ]),
        ),
      ]),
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
    final r  = min(size.width, size.height) / 2 - 6;
    final sw = r * 0.46;
    var start = -pi / 2;
    for (final s in segs) {
      final sweep = (s.amt / total) * 2 * pi;
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r - sw / 2),
        start, sweep - 0.04, false,
        Paint()..color = s.color..style = PaintingStyle.stroke..strokeWidth = sw..strokeCap = StrokeCap.butt,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter o) => o.segs != segs;
}

// ── Savings Preview ───────────────────────────────────────────────────────────

class _SavingsCard extends StatelessWidget {
  final List<SavingsGoal> goals;
  const _SavingsCard({required this.goals});

  @override
  Widget build(BuildContext context) {
    return _Card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Metas de Ahorro', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
        const SizedBox(height: 14),
        ...goals.take(3).map((g) {
          final pct = (g.current / g.target).clamp(0.0, 1.0);
          return Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Column(children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text(g.title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: Color(0xFF1E293B))),
                Text('\$${g.current.toStringAsFixed(0)} / \$${g.target.toStringAsFixed(0)}', style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
              ]),
              const SizedBox(height: 6),
              ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(value: pct, minHeight: 8, backgroundColor: const Color(0xFFE2E8F0), valueColor: AlwaysStoppedAnimation<Color>(g.color))),
            ]),
          );
        }),
      ]),
    );
  }
}

// ── Recent Transactions Card ──────────────────────────────────────────────────

class _RecentCard extends StatelessWidget {
  final List<Transaction> txs;
  const _RecentCard({required this.txs});

  @override
  Widget build(BuildContext context) {
    return _Card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Últimos movimientos', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
        const SizedBox(height: 12),
        ...txs.map((t) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(children: [
            Container(width: 40, height: 40, decoration: BoxDecoration(color: t.color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)), child: Icon(t.icon, color: t.color, size: 20)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t.title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF1E293B)), overflow: TextOverflow.ellipsis),
              Text('${t.date.day} ${_kMonths[t.date.month - 1]} · ${t.category}', style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
            ])),
            Text(
              '${t.isIncome ? '+' : '-'}\$${_fmtAmt(t.amount)}',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: t.isIncome ? kGreen : kRed),
            ),
          ]),
        )),
      ]),
    );
  }

  String _fmtAmt(double v) => v >= 1000 ? '${(v / 1000).toStringAsFixed(1)}K' : v.toStringAsFixed(0);
}

// ── Empty Home ────────────────────────────────────────────────────────────────

class _EmptyHome extends StatelessWidget {
  final VoidCallback onAdd;
  const _EmptyHome({required this.onAdd});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Column(children: [
        Container(width: 80, height: 80, decoration: BoxDecoration(color: kTeal.withValues(alpha: 0.08), shape: BoxShape.circle), child: const Icon(Icons.account_balance_wallet_rounded, size: 36, color: kTeal)),
        const SizedBox(height: 16),
        const Text('Comienza a gestionar tu dinero', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
        const SizedBox(height: 8),
        const Text('Registra ingresos y gastos\npara ver tu resumen aquí', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: Color(0xFF94A3B8), height: 1.5)),
        const SizedBox(height: 20),
        ElevatedButton.icon(
          onPressed: onAdd,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Agregar registro'),
          style: ElevatedButton.styleFrom(backgroundColor: kTeal, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), elevation: 0),
        ),
      ]),
    );
  }
}

// ── Gastos Page ───────────────────────────────────────────────────────────────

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
    final result = widget.txs.where((t) {
      final mq = t.title.toLowerCase().contains(_q.toLowerCase()) || t.category.toLowerCase().contains(_q.toLowerCase());
      final mf = _f == 'Todos' || (_f == 'Ingresos' && t.isIncome) || (_f == 'Gastos' && !t.isIncome);
      return mq && mf;
    }).toList();
    result.sort((a, b) => b.date.compareTo(a.date));
    return result;
  }

  double get _listTotal => _list.fold(0.0, (s, t) => s + (t.isIncome ? t.amount : -t.amount));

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
    final widgets  = <Widget>[];
    String? lastLbl;
    for (final t in list) {
      final lbl = _dateLabel(t.date);
      if (lbl != lastLbl) {
        lastLbl = lbl;
        widgets.add(Padding(
          padding: const EdgeInsets.fromLTRB(0, 12, 0, 6),
          child: Text(lbl, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF94A3B8), letterSpacing: 0.4)),
        ));
      }
      widgets.add(_TxCard(tx: t, onTap: () => widget.onEdit(t), onDel: () => _confirm(context, t.id)));
    }
    return widgets;
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    return Scaffold(
      backgroundColor: kBg,
      body: Column(children: [
        _TealHeader(
          title: 'Mis Registros',
          extra: TextField(
            onChanged: (v) => setState(() => _q = v),
            style: const TextStyle(fontSize: 14, color: Color(0xFF1E293B)),
            decoration: InputDecoration(
              hintText: 'Buscar por nombre o categoría...', hintStyle: const TextStyle(color: Color(0xFF94A3B8)),
              prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF94A3B8)),
              filled: true, fillColor: Colors.white, contentPadding: const EdgeInsets.symmetric(vertical: 12),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 0, 6),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: ['Todos', 'Ingresos', 'Gastos'].map((f) {
              final sel = _f == f;
              return GestureDetector(
                onTap: () => setState(() => _f = f),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                  decoration: BoxDecoration(color: sel ? kTeal : Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: sel ? kTeal : const Color(0xFFE2E8F0))),
                  child: Text(f, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: sel ? Colors.white : const Color(0xFF64748B))),
                ),
              );
            }).toList()),
          ),
        ),
        if (list.isNotEmpty) Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
          child: Row(children: [
            Text('${list.length} registro${list.length > 1 ? 's' : ''}', style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
            const Spacer(),
            Text(
              '${_listTotal >= 0 ? '+' : ''}\$${_listTotal.abs().toStringAsFixed(0)}',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: _listTotal >= 0 ? kGreen : kRed),
            ),
          ]),
        ),
        Expanded(
          child: list.isEmpty
              ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(widget.txs.isEmpty ? Icons.receipt_long_rounded : Icons.search_off_rounded, size: 52, color: Colors.grey.shade300),
                  const SizedBox(height: 12),
                  Text(widget.txs.isEmpty ? 'Sin registros aún' : 'Sin resultados', style: TextStyle(color: Colors.grey.shade400, fontSize: 15)),
                ]))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 80),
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
      title: const Text('Eliminar', style: TextStyle(fontWeight: FontWeight.bold)),
      content: const Text('¿Eliminar este registro?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar', style: TextStyle(color: Color(0xFF64748B)))),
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
    return Scaffold(
      backgroundColor: kBg,
      body: Column(children: [
        _TealHeader(title: 'Metas de Ahorro'),
        Expanded(
          child: goals.isEmpty
              ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.savings_rounded, size: 60, color: Colors.grey.shade300),
                  const SizedBox(height: 16),
                  const Text('Sin metas aún', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
                  const SizedBox(height: 8),
                  const Text('Toca + para crear tu primera meta', style: TextStyle(fontSize: 13, color: Color(0xFF94A3B8))),
                ]))
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
                  itemCount: goals.length,
                  itemBuilder: (_, i) => _GoalCard(goal: goals[i], onEdit: () => onEdit(goals[i]), onDel: () => onDel(goals[i].id)),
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
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, 3))]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 44, height: 44, decoration: BoxDecoration(color: goal.color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)), child: Icon(Icons.savings_rounded, color: goal.color, size: 22)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(goal.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
            Text('Faltan \$${(goal.target - goal.current).toStringAsFixed(0)}', style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
          ])),
          GestureDetector(onTap: onEdit, child: const Icon(Icons.edit_outlined, size: 20, color: Color(0xFF94A3B8))),
          const SizedBox(width: 10),
          GestureDetector(onTap: onDel,  child: const Icon(Icons.delete_outline_rounded, size: 20, color: Color(0xFF94A3B8))),
        ]),
        const SizedBox(height: 14),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('\$${goal.current.toStringAsFixed(0)} ahorrado', style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
          Text('${(pct * 100).toStringAsFixed(0)}%', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: goal.color)),
        ]),
        const SizedBox(height: 6),
        ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: pct, minHeight: 10, backgroundColor: const Color(0xFFE2E8F0), valueColor: AlwaysStoppedAnimation<Color>(goal.color))),
        const SizedBox(height: 4),
        Text('Meta: \$${goal.target.toStringAsFixed(0)}', style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
      ]),
    );
  }
}

// ── Más Page ──────────────────────────────────────────────────────────────────

class _MasPage extends StatelessWidget {
  final List<Transaction> txs;
  final List<SavingsGoal> goals;
  const _MasPage({required this.txs, required this.goals});

  @override
  Widget build(BuildContext context) {
    final income  = txs.where((t) =>  t.isIncome).fold(0.0, (s, t) => s + t.amount);
    final expense = txs.where((t) => !t.isIncome).fold(0.0, (s, t) => s + t.amount);
    return Scaffold(
      backgroundColor: kBg,
      body: SingleChildScrollView(child: Column(children: [
        Container(
          color: kTeal,
          child: SafeArea(bottom: false, child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            child: Column(children: [
              Container(width: 76, height: 76, decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), shape: BoxShape.circle, border: Border.all(color: Colors.white.withValues(alpha: 0.4), width: 2)), child: const Icon(Icons.person_rounded, color: Colors.white, size: 38)),
              const SizedBox(height: 10),
              const Text('Mi Perfil', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text('${txs.length} registros · ${goals.length} metas', style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 13)),
            ]),
          )),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            Row(children: [
              Expanded(child: _StatTile(label: 'Total ingresos', value: '\$${income.toStringAsFixed(0)}',  icon: Icons.south_rounded, color: kGreen)),
              const SizedBox(width: 12),
              Expanded(child: _StatTile(label: 'Total gastos',   value: '\$${expense.toStringAsFixed(0)}', icon: Icons.north_rounded, color: kRed)),
            ]),
            const SizedBox(height: 24),
            const Align(alignment: Alignment.centerLeft, child: Text('Configuración', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)))),
            const SizedBox(height: 10),
            _Opt(icon: Icons.palette_rounded,       label: 'Apariencia',       color: const Color(0xFF8B5CF6)),
            _Opt(icon: Icons.notifications_rounded, label: 'Notificaciones',   color: const Color(0xFFF59E0B)),
            _Opt(icon: Icons.lock_rounded,          label: 'Privacidad',       color: kGreen),
            _Opt(icon: Icons.help_rounded,          label: 'Ayuda y soporte',  color: const Color(0xFF3B82F6)),
            const SizedBox(height: 80),
          ]),
        ),
      ])),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label, value;
  final IconData icon;
  final Color color;
  const _StatTile({required this.label, required this.value, required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE2E8F0))),
      child: Row(children: [
        Container(width: 36, height: 36, decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)), child: Icon(icon, color: color, size: 18)),
        const SizedBox(width: 10),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
          Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
        ]),
      ]),
    );
  }
}

class _Opt extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  const _Opt({required this.icon, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFE2E8F0))),
      child: ListTile(
        leading: Container(width: 36, height: 36, decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)), child: Icon(icon, color: color, size: 18)),
        title: Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: Color(0xFF1E293B))),
        trailing: const Icon(Icons.chevron_right_rounded, color: Color(0xFF94A3B8)),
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
    final c = tx.isIncome ? kGreen : kRed;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, 2))]),
        child: Row(children: [
          Container(width: 48, height: 48, decoration: BoxDecoration(color: tx.color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)), child: Icon(tx.icon, color: tx.color, size: 24)),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tx.title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF1E293B))),
            const SizedBox(height: 3),
            Row(children: [
              Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2), decoration: BoxDecoration(color: tx.color.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(8)), child: Text(tx.category, style: TextStyle(fontSize: 11, color: tx.color, fontWeight: FontWeight.w600))),
              const SizedBox(width: 6),
              Text('${tx.date.day} ${_kMonths[tx.date.month - 1]}', style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
            ]),
          ])),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${tx.isIncome ? '+' : '-'}\$${tx.amount.toStringAsFixed(2)}', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: c)),
            if (onDel != null) ...[const SizedBox(height: 6), GestureDetector(onTap: onDel, child: const Icon(Icons.delete_outline_rounded, size: 17, color: Color(0xFFCBD5E1)))],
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
    final e  = widget.existing;
    _title   = TextEditingController(text: e?.title ?? '');
    _amount  = TextEditingController(text: e != null ? e.amount.toStringAsFixed(2) : '');
    _isIncome = e?.isIncome ?? false;
    _cat     = e != null ? kCategories.indexWhere((c) => c['label'] == e.category).clamp(0, 7) : 0;
    _date    = e?.date ?? DateTime.now();
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(colorScheme: const ColorScheme.light(primary: kTeal, onPrimary: Colors.white)),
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
            Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: const Color(0xFFE2E8F0), borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 20),
            Text(widget.existing != null ? 'Editar registro' : 'Nuevo registro', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
            const SizedBox(height: 20),
            Container(
              decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(14)),
              padding: const EdgeInsets.all(4),
              child: Row(children: [
                Expanded(child: _Toggle(label: 'Gasto',   active: !_isIncome, color: kRed,   onTap: () => setState(() => _isIncome = false))),
                Expanded(child: _Toggle(label: 'Ingreso', active:  _isIncome, color: kGreen, onTap: () => setState(() => _isIncome = true))),
              ]),
            ),
            const SizedBox(height: 16),
            _F(ctrl: _title,  hint: 'Descripción',           icon: Icons.notes_rounded),
            const SizedBox(height: 12),
            _F(ctrl: _amount, hint: 'Monto (ej: 150.00)',    icon: Icons.attach_money_rounded, num: true),
            const SizedBox(height: 12),
            GestureDetector(
              onTap: _pickDate,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFE2E8F0))),
                child: Row(children: [
                  const Icon(Icons.calendar_today_rounded, color: kTeal, size: 20),
                  const SizedBox(width: 12),
                  Text('${_date.day} ${_kMonths[_date.month - 1]} ${_date.year}', style: const TextStyle(fontSize: 14, color: Color(0xFF1E293B))),
                  const Spacer(),
                  const Icon(Icons.chevron_right_rounded, color: Color(0xFF94A3B8), size: 18),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            const Text('Categoría', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF64748B))),
            const SizedBox(height: 10),
            SizedBox(
              height: 82,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: kCategories.length,
                itemBuilder: (_, i) {
                  final cat  = kCategories[i];
                  final sel  = _cat == i;
                  final color = cat['color'] as Color;
                  return GestureDetector(
                    onTap: () => setState(() => _cat = i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      margin: const EdgeInsets.only(right: 10),
                      width: 68,
                      decoration: BoxDecoration(color: sel ? color.withValues(alpha: 0.12) : const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(14), border: Border.all(color: sel ? color : const Color(0xFFE2E8F0), width: sel ? 2 : 1)),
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
                style: ElevatedButton.styleFrom(backgroundColor: kTeal, padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), elevation: 0),
                child: Text(widget.existing != null ? 'Guardar cambios' : 'Agregar registro', style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold)),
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
    final e  = widget.existing;
    _title   = TextEditingController(text: e?.title ?? '');
    _current = TextEditingController(text: e != null ? e.current.toStringAsFixed(0) : '0');
    _target  = TextEditingController(text: e != null ? e.target.toStringAsFixed(0)  : '');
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
          Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: const Color(0xFFE2E8F0), borderRadius: BorderRadius.circular(2)))),
          const SizedBox(height: 20),
          Text(widget.existing != null ? 'Editar meta' : 'Nueva meta de ahorro', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
          const SizedBox(height: 20),
          _F(ctrl: _title,   hint: 'Nombre de la meta',       icon: Icons.flag_rounded),
          const SizedBox(height: 12),
          _F(ctrl: _current, hint: 'Monto actual ahorrado',   icon: Icons.account_balance_wallet_rounded, num: true),
          const SizedBox(height: 12),
          _F(ctrl: _target,  hint: 'Monto objetivo',          icon: Icons.track_changes_rounded, num: true),
          const SizedBox(height: 16),
          const Text('Color', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF64748B))),
          const SizedBox(height: 10),
          Row(children: List.generate(kGoalColors.length, (i) => GestureDetector(
            onTap: () => setState(() => _ci = i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              margin: const EdgeInsets.only(right: 10),
              width: 32, height: 32,
              decoration: BoxDecoration(color: kGoalColors[i], shape: BoxShape.circle, border: _ci == i ? Border.all(color: const Color(0xFF1E293B), width: 2.5) : null, boxShadow: _ci == i ? [BoxShadow(color: kGoalColors[i].withValues(alpha: 0.4), blurRadius: 6)] : null),
            ),
          ))),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _save,
              style: ElevatedButton.styleFrom(backgroundColor: kTeal, padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), elevation: 0),
              child: const Text('Guardar meta', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold)),
            ),
          ),
        ]),
      ),
    );
  }
}

// ── Shared ────────────────────────────────────────────────────────────────────

class _Card extends StatelessWidget {
  final Widget child;
  const _Card({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 12, offset: const Offset(0, 4))]),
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
        decoration: BoxDecoration(color: active ? color : Colors.transparent, borderRadius: BorderRadius.circular(10)),
        alignment: Alignment.center,
        child: Text(label, style: TextStyle(fontWeight: FontWeight.bold, color: active ? Colors.white : const Color(0xFF94A3B8), fontSize: 14)),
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
      style: const TextStyle(fontSize: 14, color: Color(0xFF1E293B)),
      decoration: InputDecoration(
        hintText: hint, hintStyle: const TextStyle(color: Color(0xFF94A3B8)),
        prefixIcon: Icon(icon, color: kTeal, size: 20),
        filled: true, fillColor: const Color(0xFFF8FAFC), contentPadding: const EdgeInsets.symmetric(vertical: 14),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
        focusedBorder:  OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: kTeal, width: 1.5)),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}
