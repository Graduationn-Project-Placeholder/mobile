import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:smartgov_mobile/l10n/app_localizations.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/providers/app_providers.dart';
import '../services/telemetry_service.dart';
import '../models/telemetry_models.dart';

/// Enhanced telemetry page with filtering capabilities and real data fetching
class TelemetryPage extends ConsumerStatefulWidget {
  const TelemetryPage({super.key});

  @override
  ConsumerState<TelemetryPage> createState() => _TelemetryPageState();
}

class _TelemetryPageState extends ConsumerState<TelemetryPage> {
  late final TelemetryService _telemetryService;
  bool _isLoading = false;
  String? _errorMessage;
  List<AggregatedTelemetryData> _telemetryData = [];
  DateTime _selectedStartDate = DateTime.now().subtract(const Duration(days: 30));
  DateTime _selectedEndDate = DateTime.now();
  TelemetryAggregation _selectedAggregation = TelemetryAggregation.daily;

  @override
  void initState() {
    super.initState();
    _telemetryService = ref.read(telemetryServiceProvider);
    _loadTelemetryData();
  }

  Future<void> _loadTelemetryData() async {
    if (_selectedStartDate.isAfter(_selectedEndDate)) {
      setState(() {
        _errorMessage = 'Start date cannot be after end date';
      });
      return;
    }

    setState(() => _isLoading = true);
    _errorMessage = null;

    try {
      final data = await _telemetryService.getAggregatedTelemetryData(
        startDate: _selectedStartDate,
        endDate: _selectedEndDate,
        aggregation: _selectedAggregation,
      );

      if (mounted) {
        setState(() {
          _telemetryData = data;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }


  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isArabic = l10n?.localeName == 'ar';
    final themeMode = ref.watch(themeModeProvider);
    final bool isDarkMode = themeMode == ThemeMode.dark ||
        (themeMode == ThemeMode.system &&
            PlatformDispatcher.instance.platformBrightness ==
                Brightness.dark);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n?.energyTelemetry ?? 'Energy Telemetry'),
        actions: [
          IconButton(
            icon: const Icon(Icons.filter_list),
            tooltip: l10n?.filter ?? 'Filter',
            onPressed: _showFilterDialog,
          ),
          IconButton(
            icon: Icon(isDarkMode ? Icons.brightness_2 : Icons.brightness_5),
            tooltip: l10n?.darkMode ?? 'Dark Mode',
            onPressed: () {
              ref.read(themeModeProvider.notifier).state =
                  isDarkMode ? ThemeMode.light : ThemeMode.dark;
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? Center(
                  child: Text(
                    'Error: $_errorMessage',
                    style: const TextStyle(color: Colors.red),
                    textAlign: TextAlign.center,
                  ),
                )
              : _telemetryData.isEmpty
                  ? Center(
                      child: Text(
                        l10n?.noDataAvailable ?? 'No data available',
                        textAlign: TextAlign.center,
                      ),
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Summary cards
                          _buildSummaryCards(l10n, isArabic),
                          const SizedBox(height: 28),

                          // Daily consumption label
                          Text(
                            l10n?.dailyConsumption ?? 'Daily Consumption (kWh)',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  color: isDarkMode
                                      ? Colors.white
                                      : AppTheme.darkGreen,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 12),

                          // Chart
                          _buildGlassmorphismCard(
                            child: SizedBox(
                              height: 260,
                              child: LineChart(
                                LineChartData(
                                  minX: 1,
                                  maxX: _telemetryData.length.toDouble(),
                                  minY: 0,
                                  maxY: _telemetryData
                                          .map((e) => e.averageValue)
                                          .reduce((a, b) => a > b ? a : b) *
                                      1.2,
                                  gridData: FlGridData(
                                    drawVerticalLine: false,
                                    getDrawingHorizontalLine: (value) => FlLine(
                                      color: isDarkMode
                                          ? Colors.white.withValues(alpha: 0.1)
                                          : AppTheme.outline.withValues(alpha: 0.75),
                                      strokeWidth: 1,
                                    ),
                                  ),
                                  titlesData: FlTitlesData(
                                    topTitles: const AxisTitles(
                                      sideTitles: SideTitles(showTitles: false),
                                    ),
                                    rightTitles: const AxisTitles(
                                      sideTitles: SideTitles(showTitles: false),
                                    ),
                                    leftTitles: AxisTitles(
                                      sideTitles: SideTitles(
                                        showTitles: true,
                                        reservedSize: 34,
                                        getTitlesWidget: (value, meta) => Text(
                                          value.toInt().toString(),
                                          style: TextStyle(
                                            color: isDarkMode
                                                ? Colors.white
                                                : AppTheme.midnightGreen,
                                            fontSize: 11,
                                          ),
                                        ),
                                      ),
                                    ),
                                    bottomTitles: AxisTitles(
                                      sideTitles: SideTitles(
                                        showTitles: true,
                                        reservedSize: 28,
                                        getTitlesWidget: (value, meta) {
                                          final index = value.toInt() - 1;
                                          if (index < 0 ||
                                              index >= _telemetryData.length) {
                                            return const SizedBox.shrink();
                                          }

                                          final data = _telemetryData[index];
                                          String label;

                                          switch (_selectedAggregation) {
                                            case TelemetryAggregation.daily:
                                              label =
                                                  '${data.periodStart.day}';
                                              break;
                                            case TelemetryAggregation.weekly:
                                              // Calculate week of year: days since Jan 1 divided by 7, rounded up
                                              final jan1 = DateTime(data.periodStart.year);
                                              final daysSinceJan1 = data.periodStart.difference(jan1).inDays;
                                              final weekOfYear = (daysSinceJan1 / 7).ceil();
                                              label = 'W$weekOfYear';
                                              break;
                                            case TelemetryAggregation.monthly:
                                              label =
                                                  '${data.periodStart.month}';
                                              break;
                                            default:
                                              label =
                                                  '${data.periodStart.day}';
                                          }

                                          return Text(
                                            label,
                                            style: TextStyle(
                                              color: isDarkMode
                                                  ? Colors.white
                                                  : AppTheme.midnightGreen,
                                              fontSize: 11,
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                  ),
                                  borderData: FlBorderData(show: false),
                                  lineBarsData: [
                                    LineChartBarData(
                                      spots: _telemetryData.asMap().entries.map(
                                                (entry) => FlSpot(
                                                    entry.key + 1.toDouble(),
                                                    entry.value.averageValue),
                                              ).toList(),
                                      isCurved: true,
                                      color: isDarkMode
                                          ? Colors.lightBlueAccent
                                          : AppTheme.mossGreen,
                                      barWidth: 3,
                                      dotData: const FlDotData(show: false),
                                      belowBarData: BarAreaData(
                                        show: true,
                                        color: isDarkMode
                                            ? Colors.lightBlueAccent
                                                .withValues(alpha: 0.1)
                                            : AppTheme.mossGreen
                                                .withValues(alpha: 0.14),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),

                          // Data info
                          Text(
                            isArabic
                                ? 'بيانات تظهر الاستهلاك من $_selectedStartDate إلى $_selectedEndDate'
                                : 'Showing data from $_selectedStartDate to $_selectedEndDate',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: isDarkMode
                                      ? Colors.white70
                                      : AppTheme.midnightGreen,
                                ),
                          ),
                        ],
                      ),
                    ),
    );
  }

  /// Creates a card with glassmorphism effect
  Widget _buildGlassmorphismCard({required Widget child}) {
    final themeMode = ref.watch(themeModeProvider);
    final bool isDarkModeCheck = themeMode == ThemeMode.dark ||
        (themeMode == ThemeMode.system &&
            PlatformDispatcher.instance.platformBrightness ==
                Brightness.dark);
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: isDarkModeCheck ? 10 : 5,
          sigmaY: isDarkModeCheck ? 10 : 5,
        ),
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isDarkModeCheck
                  ? [
                      Colors.black.withValues(alpha: 0.3),
                      Colors.black.withValues(alpha: 0.1),
                    ]
                  : [
                      Colors.white.withValues(alpha: 0.7),
                      Colors.white.withValues(alpha: 0.4),
                    ],
            ),
            border: Border.all(
              color: isDarkModeCheck
                  ? Colors.white.withValues(alpha: 0.2)
                  : Colors.black.withValues(alpha: 0.1),
              width: 1.5,
            ),
          ),
          child: child,
        ),
      ),
    );
  }

  Widget _buildSummaryCards(AppLocalizations? l10n, bool isArabic) {
    if (_telemetryData.isEmpty) return const SizedBox.shrink();

    final total = _telemetryData
        .map((e) => e.totalValue)
        .reduce((a, b) => a + b);
    final average = _telemetryData
        .map((e) => e.averageValue)
        .reduce((a, b) => a + b) / _telemetryData.length;
    final max = _telemetryData
        .map((e) => e.maxValue)
        .reduce((a, b) => a > b ? a : b);

    return Row(
      children: [
        Expanded(
          child: _buildSummaryCardGlassmorphic(
            l10n == null ? 'Total Consumption' : l10n.totalConsumption,
            '${total.toStringAsFixed(1)} kWh',
            Icons.electric_meter_outlined,
            isArabic ? 'الحجم الإجمالي' : 'Total Volume',
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildSummaryCardGlassmorphic(
            l10n == null ? 'Average Consumption' : l10n.averageConsumption,
            '${average.toStringAsFixed(2)} kWh/day',
            Icons.show_chart_outlined,
            isArabic ? 'الاستهلاك المتوسط' : 'Average',
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildSummaryCardGlassmorphic(
            l10n == null ? 'Peak Consumption' : l10n.peakConsumption,
            '${max.toStringAsFixed(1)} kWh',
            Icons.trending_up,
            isArabic ? 'الاستهلاك الأقصى' : 'Peak',
          ),
        ),
      ],
    );
  }

  Widget _buildSummaryCardGlassmorphic(
      String title, String value, IconData icon, String subtitle) {
    final themeMode = ref.watch(themeModeProvider);
    final bool isDarkMode = themeMode == ThemeMode.dark ||
        (themeMode == ThemeMode.system &&
            PlatformDispatcher.instance.platformBrightness ==
                Brightness.dark);

    return _buildGlassmorphismCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 28, color: isDarkMode ? Colors.lightBlueAccent : AppTheme.darkGreen),
            const SizedBox(height: 8),
            Text(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: isDarkMode ? Colors.white : AppTheme.darkGreen,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              title,
              style: TextStyle(
                fontSize: 14,
                color: isDarkMode ? Colors.white70 : AppTheme.midnightGreen,
              ),
              textAlign: TextAlign.center,
            ),
            if (subtitle.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 12,
                  color: isDarkMode ? Colors.white60 : AppTheme.midnightGreen,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _showFilterDialog() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: _FilterContent(
          startDate: _selectedStartDate,
          endDate: _selectedEndDate,
          aggregation: _selectedAggregation,
          onApply: (startDate, endDate, aggregation) {
            setState(() {
              _selectedStartDate = startDate;
              _selectedEndDate = endDate;
              _selectedAggregation = aggregation;
            });
            Navigator.of(context).pop();
            _loadTelemetryData();
          },
        ),
      ),
    );
  }
}

/// Filter content widget for the telemetry page
class _FilterContent extends ConsumerStatefulWidget {
  const _FilterContent({
    required this.startDate,
    required this.endDate,
    required this.aggregation,
    required this.onApply,
  });

  final DateTime startDate;
  final DateTime endDate;
  final TelemetryAggregation aggregation;
  final Function(DateTime startDate, DateTime endDate, TelemetryAggregation aggregation)
      onApply;

  @override
  ConsumerState<_FilterContent> createState() => _FilterContentState();
}

class _FilterContentState extends ConsumerState<_FilterContent> {
  late DateTime _startDate;
  late DateTime _endDate;
  late TelemetryAggregation _aggregation;
  String _selectedPreset = 'Custom Range';

  @override
  void initState() {
    super.initState();
    _startDate = widget.startDate;
    _endDate = widget.endDate;
    _aggregation = widget.aggregation;
  }

  void _applyPreset(String preset) {
    final now = DateTime.now();
    DateTime startDate;
    DateTime endDate;

    switch (preset) {
      case 'Today':
        startDate = DateTime(now.year, now.month, now.day);
        endDate = now;
        break;
      case 'Yesterday':
        final yesterday = now.subtract(const Duration(days: 1));
        startDate = DateTime(yesterday.year, yesterday.month, yesterday.day);
        endDate =
            DateTime(yesterday.year, yesterday.month, yesterday.day, 23, 59, 59);
        break;
      case 'This Week':
        startDate = now.subtract(Duration(days: now.weekday - 1));
        startDate = DateTime(startDate.year, startDate.month, startDate.day);
        endDate = now;
        break;
      case 'Last Week':
        final lastWeek = now.subtract(const Duration(days: 7));
        startDate = lastWeek.subtract(Duration(days: lastWeek.weekday - 1));
        startDate = DateTime(startDate.year, startDate.month, startDate.day);
        endDate = startDate.add(const Duration(days: 6, hours: 23, minutes: 59, seconds: 59));
        break;
      case 'This Month':
        startDate = DateTime(now.year, now.month, 1);
        endDate = now;
        break;
      case 'Last Month':
        final lastMonth = DateTime(now.year, now.month - 1, now.day);
        startDate = DateTime(lastMonth.year, lastMonth.month, 1);
        endDate = DateTime(now.year, now.month, 0, 23, 59, 59);
        break;
      case 'This Quarter':
        final currentQuarter = (now.month - 1) ~/ 3;
        startDate = DateTime(now.year, currentQuarter * 3 + 1, 1);
        endDate = now;
        break;
      case 'Custom Range':
      default:
        startDate = widget.startDate;
        endDate = widget.endDate;
        break;
    }

    setState(() {
      _selectedPreset = preset;
      _startDate = startDate;
      _endDate = endDate;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isArabic = l10n?.localeName == 'ar';
    final themeMode = ref.watch(themeModeProvider);
    final bool isDarkMode = themeMode == ThemeMode.dark ||
        (themeMode == ThemeMode.system &&
            PlatformDispatcher.instance.platformBrightness ==
                Brightness.dark);

    return Consumer(
      builder: (context, ref, child) => _buildGlassmorphismContainer(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Row(
              children: [
                Text(
                  l10n?.filter ?? 'Filter',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: isDarkMode ? Colors.white : AppTheme.darkGreen,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // Preset time range selector
            _buildPresetSelector(l10n, isArabic, isDarkMode),
            const SizedBox(height: 24),

            // Date range selection
            _buildDateRangeSelector(l10n, isArabic, isDarkMode),
            const SizedBox(height: 20),

            // Aggregation selection
            _buildAggregationSelector(l10n, isArabic, isDarkMode),
            const SizedBox(height: 24),

            // Apply button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  widget.onApply(_startDate, _endDate, _aggregation);
                },
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  l10n?.apply ?? 'Apply',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPresetSelector(
      AppLocalizations? l10n, bool isArabic, bool isDarkMode) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n?.presetRange ?? 'Preset Range',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: isDarkMode ? Colors.white : AppTheme.darkGreen,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _buildPresetChipGlassmorphic(
              l10n?.today ?? 'Today',
              'Today',
              _selectedPreset == 'Today',
              (preset) => _applyPreset(preset),
              isArabic,
              isDarkMode,
            ),
            _buildPresetChipGlassmorphic(
              l10n?.yesterday ?? 'Yesterday',
              'Yesterday',
              _selectedPreset == 'Yesterday',
              (preset) => _applyPreset(preset),
              isArabic,
              isDarkMode,
            ),
            _buildPresetChipGlassmorphic(
              l10n?.thisWeek ?? 'This Week',
              'This Week',
              _selectedPreset == 'This Week',
              (preset) => _applyPreset(preset),
              isArabic,
              isDarkMode,
            ),
            _buildPresetChipGlassmorphic(
              l10n?.lastWeek ?? 'Last Week',
              'Last Week',
              _selectedPreset == 'Last Week',
              (preset) => _applyPreset(preset),
              isArabic,
              isDarkMode,
            ),
            _buildPresetChipGlassmorphic(
              l10n?.thisMonth ?? 'This Month',
              'This Month',
              _selectedPreset == 'This Month',
              (preset) => _applyPreset(preset),
              isArabic,
              isDarkMode,
            ),
            _buildPresetChipGlassmorphic(
              l10n?.lastMonth ?? 'Last Month',
              'Last Month',
              _selectedPreset == 'Last Month',
              (preset) => _applyPreset(preset),
              isArabic,
              isDarkMode,
            ),
            _buildPresetChipGlassmorphic(
              l10n?.thisQuarter ?? 'This Quarter',
              'This Quarter',
              _selectedPreset == 'This Quarter',
              (preset) => _applyPreset(preset),
              isArabic,
              isDarkMode,
            ),
            _buildPresetChipGlassmorphic(
              l10n?.customRange ?? 'Custom Range',
              'Custom Range',
              _selectedPreset == 'Custom Range',
              (preset) => _applyPreset(preset),
              isArabic,
              isDarkMode,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPresetChipGlassmorphic(String label, String value,
      bool isSelected, Function(String) onSelected, bool isArabic, bool isDarkMode) {
    return _buildGlassmorphismContainer(
      child: FilterChip(
        label: Text(
          label,
          style: TextStyle(
            color: isSelected
                ? Colors.white
                : isDarkMode
                    ? Colors.white60
                    : AppTheme.midnightGreen,
          ),
        ),
        selected: isSelected,
        onSelected: (selected) {
          if (selected) {
            onSelected(value);
          }
        },
        selectedColor: isDarkMode
            ? Colors.blueAccent.withValues(alpha: 0.3)
            : AppTheme.mossGreen.withValues(alpha: 0.2),
        backgroundColor: Colors.transparent,
        labelStyle: TextStyle(
          color: isSelected
              ? Colors.white
              : isDarkMode
                  ? Colors.white60
                  : AppTheme.midnightGreen,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: isSelected
                ? (isDarkMode ? Colors.blueAccent : AppTheme.mossGreen)
                : (isDarkMode
                    ? Colors.white30
                    : AppTheme.outline),
          ),
        ),
      ),
    );
  }

  /// Creates a container with glassmorphism effect
  Widget _buildGlassmorphismContainer({required Widget child}) {
    final themeMode = ref.watch(themeModeProvider);
    final bool isDarkModeCheck = themeMode == ThemeMode.dark ||
        (themeMode == ThemeMode.system &&
            PlatformDispatcher.instance.platformBrightness ==
                Brightness.dark);
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: isDarkModeCheck ? 15 : 10,
          sigmaY: isDarkModeCheck ? 15 : 10,
        ),
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isDarkModeCheck
                  ? [
                      Colors.black.withValues(alpha: 0.4),
                      Colors.black.withValues(alpha: 0.2),
                    ]
                    : [
                        Colors.white.withValues(alpha: 0.8),
                        Colors.white.withValues(alpha: 0.6),
                      ],
            ),
            border: Border.all(
              color: isDarkModeCheck
                  ? Colors.white.withValues(alpha: 0.3)
                  : Colors.black.withValues(alpha: 0.1),
              width: 1,
            ),
          ),
          child: child,
        ),
      ),
    );
  }

  Widget _buildDateRangeSelector(
      AppLocalizations? l10n, bool isArabic, bool isDarkMode) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n?.dateRange ?? 'Date Range',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: isDarkMode ? Colors.white : AppTheme.darkGreen,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _buildDatePickerGlassmorphic(
                context,
                l10n?.startDate ?? 'Start Date',
                _startDate,
                (date) => _startDate = date,
                isArabic,
                isDarkMode,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildDatePickerGlassmorphic(
                context,
                l10n?.endDate ?? 'End Date',
                _endDate,
                (date) => _endDate = date,
                isArabic,
                isDarkMode,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDatePickerGlassmorphic(BuildContext context, String label, DateTime selectedDate,
      Function(DateTime) onChanged, bool isArabic, bool isDarkMode) {
    return _buildGlassmorphismContainer(
      child: InkWell(
        onTap: () async {
          final DateTime? picked = await showDatePicker(
            context: context,
            initialDate: selectedDate,
            firstDate: DateTime.now().subtract(const Duration(days: 365)),
            lastDate: DateTime.now(),
          );
          if (picked != null) {
            onChanged(picked);
          }
        },
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            labelStyle: TextStyle(
              color: isDarkMode ? Colors.white60 : AppTheme.midnightGreen,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(
                color: isDarkMode ? Colors.white30 : AppTheme.outline,
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(
                color: isDarkMode ? Colors.white30 : AppTheme.outline,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(
                color: isDarkMode ? Colors.white : AppTheme.darkGreen,
                width: 2,
              ),
            ),
            filled: true,
            fillColor: isDarkMode
                ? Colors.white.withValues(alpha: 0.05)
                : Colors.white,
          ),
          child: Text(
            "${selectedDate.year}-${selectedDate.month.toString().padLeft(2, '0')}-${selectedDate.day.toString().padLeft(2, '0')}",
            style: TextStyle(
              fontSize: 16,
              color: isDarkMode ? Colors.white : AppTheme.darkGreen,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAggregationSelector(
      AppLocalizations? l10n, bool isArabic, bool isDarkMode) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n?.aggregationLevel ?? 'Aggregation Level',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: isDarkMode ? Colors.white : AppTheme.darkGreen,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            _buildAggregationChipGlassmorphic(
              l10n?.hourly ?? 'Hourly',
              TelemetryAggregation.hourly,
              _aggregation,
                  (agg) => _aggregation = agg,
              isArabic,
              isDarkMode,
            ),
            _buildAggregationChipGlassmorphic(
              l10n?.daily ?? 'Daily',
              TelemetryAggregation.daily,
              _aggregation,
                  (agg) => _aggregation = agg,
              isArabic,
              isDarkMode,
            ),
            _buildAggregationChipGlassmorphic(
              l10n?.weekly ?? 'Weekly',
              TelemetryAggregation.weekly,
              _aggregation,
                  (agg) => _aggregation = agg,
              isArabic,
              isDarkMode,
            ),
            _buildAggregationChipGlassmorphic(
              l10n?.monthly ?? 'Monthly',
              TelemetryAggregation.monthly,
              _aggregation,
                  (agg) => _aggregation = agg,
              isArabic,
              isDarkMode,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAggregationChipGlassmorphic(String label, TelemetryAggregation value,
      TelemetryAggregation currentValue, Function(TelemetryAggregation) onSelected,
      bool isArabic, bool isDarkMode) {
    final bool isSelected = value == currentValue;

    return _buildGlassmorphismContainer(
      child: FilterChip(
        label: Text(
          label,
          style: TextStyle(
            color: isSelected
                ? Colors.white
                : isDarkMode
                    ? Colors.white60
                    : AppTheme.midnightGreen,
          ),
        ),
        selected: isSelected,
        onSelected: (selected) {
          if (selected) {
            onSelected(value);
          }
        },
        selectedColor: isDarkMode
            ? Colors.blueAccent.withValues(alpha: 0.3)
            : AppTheme.mossGreen.withValues(alpha: 0.2),
        backgroundColor: Colors.transparent,
        labelStyle: TextStyle(
          color: isSelected
              ? Colors.white
              : isDarkMode
                  ? Colors.white60
                  : AppTheme.midnightGreen,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: isSelected
                ? (isDarkMode ? Colors.blueAccent : AppTheme.mossGreen)
                : (isDarkMode
                    ? Colors.white30
                    : AppTheme.outline),
          ),
        ),
      ),
    );
  }
}