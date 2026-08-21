import 'dart:math';
import 'package:firebase_auth/firebase_auth.dart';

import 'data_proxy_service.dart';

class LearningConcept {
  final String name, prerequisite;
  final int attempts, correct;
  final double accuracy, recency, confidence, stability;
  final DateTime lastAttempt;
  const LearningConcept({required this.name,required this.prerequisite,required this.attempts,required this.correct,required this.accuracy,required this.recency,required this.confidence,required this.stability,required this.lastAttempt});
  String get status { if(stability>=.80)return 'Mastered'; if(stability>=.60)return 'Stable'; if(stability>=.40)return 'At Risk'; return 'Critical'; }
  String get emoji { if(stability>=.80)return '🟢'; if(stability>=.60)return '🟡'; if(stability>=.40)return '🟠'; return '🔴'; }
}

/// A concept's spaced-repetition schedule, computed with the SM-2
/// algorithm (the same approach behind apps like Anki). Concepts you
/// keep getting right get spaced further and further apart;
/// concepts you get wrong reset back to a 1-day review.
class ConceptSchedule {
  final String concept;
  final String documentName;
  final double easeFactor;
  final int intervalDays;
  final int repetitions;
  final DateTime nextReviewDate;
  final DateTime? lastReviewedAt;

  const ConceptSchedule({
    required this.concept,
    required this.documentName,
    required this.easeFactor,
    required this.intervalDays,
    required this.repetitions,
    required this.nextReviewDate,
    this.lastReviewedAt,
  });

  /// How many days overdue this concept is (0 = due today).
  int get daysOverdue {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(
      nextReviewDate.year,
      nextReviewDate.month,
      nextReviewDate.day,
    );
    return today.difference(due).inDays;
  }
}

class LearningService {
  String? get email=>FirebaseAuth.instance.currentUser?.email;

  Future<void> recordQuizResults({required List<Map<String,dynamic>> results,String? documentName}) async {
    final ownerEmail=email; if(ownerEmail==null||ownerEmail.isEmpty||results.isEmpty)return;
    final rows=results.map((r)=>{'owner_email':ownerEmail,'document_name':documentName??'','concept':_clean(r['concept'],'General'),'prerequisite':_clean(r['prerequisite'],''),'correct':r['correct']==true,'difficulty':_clean(r['difficulty'],'medium')}).toList();
    await DataProxyService.insertLearningProgress(rows);

    // Update the spaced-repetition schedule for every concept this
    // quiz touched. Best-effort: if the concept_schedule table
    // hasn't been created yet (see README), this silently no-ops
    // instead of breaking quiz submission.
    final concepts = rows.map((r) => r['concept'].toString()).toSet();

    for (final concept in concepts) {
      if (concept.isEmpty || concept.toLowerCase() == 'general') continue;

      final quality = _qualityForConcept(rows, concept);

      await _updateSchedule(
        ownerEmail: ownerEmail,
        concept: concept,
        documentName: documentName ?? '',
        quality: quality,
      );
    }
  }

  /// Maps how well the user did on a concept within one quiz to the
  /// 0-5 "quality" score SM-2 expects.
  double _qualityForConcept(List<Map<String, dynamic>> rows, String concept) {
    final attempts = rows.where((r) => r['concept'] == concept).toList();
    if (attempts.isEmpty) return 3;

    final correct = attempts.where((r) => r['correct'] == true).length;
    final ratio = correct / attempts.length;

    if (ratio >= 1.0) return 5;
    if (ratio >= 0.5) return 4;
    if (ratio > 0) return 2;
    return 1;
  }

  Future<void> _updateSchedule({
    required String ownerEmail,
    required String concept,
    required String documentName,
    required double quality,
  }) async {
    Map<String, dynamic>? existing;

    try {
      existing = await DataProxyService.getConceptScheduleOne(concept);
    } catch (e) {
      print('Could not read review schedule for "$concept": $e');
      return;
    }

    var easeFactor = (existing?['ease_factor'] as num?)?.toDouble() ?? 2.5;
    var repetitions = (existing?['repetitions'] as num?)?.toInt() ?? 0;
    var intervalDays = (existing?['interval_days'] as num?)?.toInt() ?? 0;

    if (quality < 3) {
      // Got it wrong (or mostly wrong) — reset and make it
      // reviewable right away (interval 0 = due today) instead of
      // waiting a day, so a shaky concept doesn't linger unpracticed.
      repetitions = 0;
      intervalDays = 0;
    } else {
      if (repetitions == 0) {
        intervalDays = 1;
      } else if (repetitions == 1) {
        intervalDays = 6;
      } else {
        intervalDays = (intervalDays * easeFactor).round();
      }
      repetitions += 1;
    }

    easeFactor =
        easeFactor + (0.1 - (5 - quality) * (0.08 + (5 - quality) * 0.02));
    if (easeFactor < 1.3) easeFactor = 1.3;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final nextReview = today.add(Duration(days: intervalDays));

    try {
      await DataProxyService.upsertConceptSchedule({
        'owner_email': ownerEmail,
        'concept': concept,
        'document_name': documentName,
        'ease_factor': easeFactor,
        'interval_days': intervalDays,
        'repetitions': repetitions,
        'next_review_date':
            nextReview.toIso8601String().substring(0, 10),
        'last_reviewed_at': now.toIso8601String(),
      });
    } catch (e) {
      print('Could not update review schedule for "$concept": $e');
    }
  }

  /// Concepts whose next scheduled review date has arrived (or
  /// passed), soonest-due first.
  Future<List<ConceptSchedule>> getDueConcepts() async {
    final ownerEmail = email;
    if (ownerEmail == null || ownerEmail.isEmpty) return [];

    List<Map<String, dynamic>> response;

    try {
      response = await DataProxyService.listConceptSchedule();
    } catch (e) {
      // Most likely the concept_schedule table doesn't exist yet.
      print('Could not load review schedule: $e');
      return [];
    }

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final due = <ConceptSchedule>[];

    for (final raw in response) {
      final row = Map<String, dynamic>.from(raw);

      final nextReview =
          DateTime.tryParse(row['next_review_date']?.toString() ?? '');

      if (nextReview == null) continue;
      if (nextReview.isAfter(today)) continue;

      due.add(
        ConceptSchedule(
          concept: row['concept']?.toString() ?? '',
          documentName: row['document_name']?.toString() ?? '',
          easeFactor: (row['ease_factor'] as num?)?.toDouble() ?? 2.5,
          intervalDays: (row['interval_days'] as num?)?.toInt() ?? 0,
          repetitions: (row['repetitions'] as num?)?.toInt() ?? 0,
          nextReviewDate: nextReview,
          lastReviewedAt:
              DateTime.tryParse(row['last_reviewed_at']?.toString() ?? ''),
        ),
      );
    }

    return due;
  }

  Future<List<LearningConcept>> getKnowledgeState({String? documentName}) async {
    final ownerEmail=email; if(ownerEmail==null||ownerEmail.isEmpty)return[];
    final response=await DataProxyService.listLearningProgress(documentName: documentName);
    final grouped=<String,List<Map<String,dynamic>>>{};
    for(final raw in response){final row=Map<String,dynamic>.from(raw);final concept=_normaliseConcept(row['concept']);if(concept.isEmpty||concept.toLowerCase()=='general')continue;row['concept']=concept;grouped.putIfAbsent(concept,()=>[]).add(row);}
    final now=DateTime.now();final concepts=<LearningConcept>[];
    for(final entry in grouped.entries){
      final events=entry.value;final attempts=events.length;final correct=events.where((e)=>e['correct']==true).length;final accuracy=correct/attempts;
      final dates=events.map((e)=>DateTime.tryParse(e['created_at']?.toString()??'')).whereType<DateTime>().toList()..sort();
      final lastAttempt=dates.isEmpty?now:dates.last;final daysSince=max(0,now.difference(lastAttempt).inHours)/24.0;final recency=exp(-daysSince/14.0).clamp(0.0,1.0);final confidence=min(attempts/5.0,1.0);final stability=((.55*accuracy)+(.25*recency)+(.20*confidence)).clamp(0.0,1.0);
      var prerequisite='';for(final event in events.reversed){final p=_normaliseConcept(event['prerequisite']);if(p.isNotEmpty&&p.toLowerCase()!=entry.key.toLowerCase()&&p.toLowerCase()!='general'){prerequisite=p;break;}}
      concepts.add(LearningConcept(name:entry.key,prerequisite:prerequisite,attempts:attempts,correct:correct,accuracy:accuracy,recency:recency,confidence:confidence,stability:stability,lastAttempt:lastAttempt));
    }
    concepts.sort((a,b)=>a.stability.compareTo(b.stability));return concepts;
  }

  LearningConcept? getPriorityConcept(List<LearningConcept> concepts){
    if(concepts.isEmpty)return null;final byName={for(final c in concepts)c.name.toLowerCase():c};
    for(final c in concepts){final p=c.prerequisite.trim();if(p.isEmpty)continue;final pc=byName[p.toLowerCase()];if(pc!=null&&pc.stability<.60)return pc;}
    final ranked=List<LearningConcept>.from(concepts);ranked.sort((a,b){final ap=(1-a.stability)*(a.prerequisite.isNotEmpty?1.10:1.0);final bp=(1-b.stability)*(b.prerequisite.isNotEmpty?1.10:1.0);return bp.compareTo(ap);});return ranked.first;
  }
  String adaptiveDifficulty(LearningConcept? priority){if(priority==null)return'medium';if(priority.stability<.40)return'easy';if(priority.stability<.70)return'medium';return'hard';}
  double overallStability(List<LearningConcept> concepts){if(concepts.isEmpty)return 0;return concepts.map((c)=>c.stability).reduce((a,b)=>a+b)/concepts.length;}
  String _clean(dynamic value,String fallback){final t=value?.toString().trim()??'';return t.isEmpty?fallback:t;}
  String _normaliseConcept(dynamic value){var t=value?.toString().trim()??'';t=t.replaceAll(RegExp(r'\s+'),' ');if(t.isEmpty)return'';return t.length>70?t.substring(0,70).trim():t;}
}
