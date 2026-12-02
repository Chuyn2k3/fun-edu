import 'dart:math' as math;

import '../explore/explore_island.dart';
import '../learning/writing_ladder.dart';

/// What ChipChip gives without the lifetime unlock (spec
/// docs/superpowers/specs/2026-12-02-mo-khoa-tron-doi-design.md §4).
const lifetimeProductId = 'funedu_unlock_lifetime';

/// Free levels of Toán, Tiếng Việt and Tiếng Anh (indexes 0–2).
const freeLevelCount = 3;

/// Free levels of the first explore island (indexes 0–1); the others are
/// locked.
const freeExploreLevelCount = 2;

const _countedSubjects = {'toan', 'tieng-viet', 'tieng-anh'};

/// Basic strokes and digits are free; letters, capitals and tone marks are
/// not.
bool isGlyphFree(String id) => id.startsWith('net-') || id.startsWith('so-');

/// The last free level index of [subject] ('toan', 'tieng-viet',
/// 'tieng-anh', 'viet' — the writing ladder — or an explore island id);
/// -1 when nothing is free (a locked island).
int lastFreeLevel(String subject) {
  if (_countedSubjects.contains(subject)) return freeLevelCount - 1;
  if (subject == 'viet') {
    var last = -1;
    for (var i = 0; i < writingLadder.length; i++) {
      if (isGlyphFree(writingLadder[i])) last = i;
    }
    return last;
  }
  if (exploreIslands.isNotEmpty && exploreIslands.first.id == subject) {
    return freeExploreLevelCount - 1;
  }
  return -1;
}

bool isLevelFree(String subject, int index) {
  if (subject == 'viet') {
    return index >= 0 &&
        index < writingLadder.length &&
        isGlyphFree(writingLadder[index]);
  }
  return index <= lastFreeLevel(subject);
}

/// The level the child plays: [stored] once unlocked, otherwise no higher
/// than the last free level (0 when nothing is free).
int effectiveLevel(String subject, int stored, {required bool unlocked}) {
  if (unlocked) return stored;
  return math.min(stored, math.max(0, lastFreeLevel(subject)));
}
