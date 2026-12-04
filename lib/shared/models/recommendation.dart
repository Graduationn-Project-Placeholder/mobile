import 'package:equatable/equatable.dart';
import '../../core/constants/app_constants.dart';

class Recommendation extends Equatable {
  final String id;
  final String userId;
  final String title;
  final String reason;
  final String action;
  final String priority;
  final DateTime createdAt;
  final String? relatedMetric;
  final double? relatedValue;
  final String? baselineComparison;
  final bool acknowledged;
  final bool completed;
  final DateTime? acknowledgedAt;
  final DateTime? completedAt;
  final String? ruleId;

  const Recommendation({
    required this.id,
    required this.userId,
    required this.title,
    required this.reason,
    required this.action,
    required this.priority,
    required this.createdAt,
    this.relatedMetric,
    this.relatedValue,
    this.baselineComparison,
    this.acknowledged = false,
    this.completed = false,
    this.acknowledgedAt,
    this.completedAt,
    this.ruleId,
  });

  factory Recommendation.fromJson(Map<String, dynamic> json) {
    return Recommendation(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      title: json['title'] as String,
      reason: json['reason'] as String,
      action: json['action'] as String,
      priority: json['priority'] as String? ?? AppConstants.priorityMedium,
      createdAt: DateTime.parse(json['created_at'] as String),
      relatedMetric: json['related_metric'] as String?,
      relatedValue: (json['related_value'] as num?)?.toDouble(),
      baselineComparison: json['baseline_comparison'] as String?,
      acknowledged: json['acknowledged'] as bool? ?? false,
      completed: json['completed'] as bool? ?? false,
      acknowledgedAt: json['acknowledged_at'] != null
          ? DateTime.parse(json['acknowledged_at'] as String)
          : null,
      completedAt: json['completed_at'] != null
          ? DateTime.parse(json['completed_at'] as String)
          : null,
      ruleId: json['rule_id'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'user_id': userId,
        'title': title,
        'reason': reason,
        'action': action,
        'priority': priority,
        'created_at': createdAt.toIso8601String(),
        'related_metric': relatedMetric,
        'related_value': relatedValue,
        'baseline_comparison': baselineComparison,
        'acknowledged': acknowledged,
        'completed': completed,
        'acknowledged_at': acknowledgedAt?.toIso8601String(),
        'completed_at': completedAt?.toIso8601String(),
        'rule_id': ruleId,
      };

  Recommendation copyWith({
    bool? acknowledged,
    bool? completed,
    DateTime? acknowledgedAt,
    DateTime? completedAt,
  }) {
    return Recommendation(
      id: id,
      userId: userId,
      title: title,
      reason: reason,
      action: action,
      priority: priority,
      createdAt: createdAt,
      relatedMetric: relatedMetric,
      relatedValue: relatedValue,
      baselineComparison: baselineComparison,
      acknowledged: acknowledged ?? this.acknowledged,
      completed: completed ?? this.completed,
      acknowledgedAt: acknowledgedAt ?? this.acknowledgedAt,
      completedAt: completedAt ?? this.completedAt,
      ruleId: ruleId,
    );
  }

  @override
  List<Object?> get props => [
        id,
        userId,
        title,
        reason,
        action,
        priority,
        createdAt,
        relatedMetric,
        relatedValue,
        baselineComparison,
        acknowledged,
        completed,
        acknowledgedAt,
        completedAt,
        ruleId,
      ];
}
