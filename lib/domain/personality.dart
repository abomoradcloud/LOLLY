import 'dart:convert';
import 'dart:math';

import 'lolly_animation.dart';
import 'models.dart';

final class DialogueCatalog {
  DialogueCatalog(this._lines);

  factory DialogueCatalog.fromJson(String value) {
    final decoded = jsonDecode(value) as Map<String, Object?>;
    return DialogueCatalog({
      for (final event in CompanionEvent.values)
        event: List<String>.from(decoded[event.name] as List? ?? const []),
    });
  }

  final Map<CompanionEvent, List<String>> _lines;

  List<String> operator [](CompanionEvent event) => _lines[event] ?? const [];
}

final class LollyDialogue {
  LollyDialogue(this.catalog, this._random);
  final DialogueCatalog catalog;
  final Random _random;
  final Map<CompanionEvent, String> _previous = {};
  String? _lastLine;
  Duration? _lastSpoken;

  String? choose(
    CompanionEvent event,
    Duration now,
    Preferences settings, {
    required bool essential,
  }) {
    if (settings.silent || (!essential && settings.intensity == 1)) return null;
    final last = _lastSpoken;
    final cooldown = Duration(
      seconds: essential
          ? 1
          : settings.intensity == 3
          ? 4
          : 9,
    );
    if (last != null && now - last < cooldown) return null;
    final variants = catalog[event];
    if (variants.isEmpty) return null;
    final alternatives = variants
        .where((line) => line != _lastLine && line != _previous[event])
        .toList();
    final choices = alternatives.isEmpty
        ? variants.where((line) => line != _lastLine).toList()
        : alternatives;
    if (choices.isEmpty) return null;
    final chosen = choices[_random.nextInt(choices.length)];
    _previous[event] = chosen;
    _lastSpoken = now;
    _lastLine = chosen;
    return chosen;
  }
}

final class Reaction {
  const Reaction(this.pose, {this.line, this.startedAt = Duration.zero});
  final Pose pose;
  final String? line;
  final Duration startedAt;
}

typedef CharacterTransition = void Function(
  Reaction previous,
  Reaction current,
  CompanionEvent? cause,
);

final class LollyCharacterController {
  LollyCharacterController(
    DialogueCatalog catalog, {
    this.animations = const LollyAnimations(),
    Random? random,
    this.onTransition,
    this.onCompleted,
  }) : _random = random ?? Random(),
       _dialogue = LollyDialogue(catalog, random ?? Random());

  final LollyAnimations animations;
  final Random _random;
  final LollyDialogue _dialogue;
  final CharacterTransition? onTransition;
  final void Function(Pose pose)? onCompleted;
  final Set<(CompanionEvent, String)> _seen = {};
  Reaction current = const Reaction(Pose.idle);
  Pose _steady = Pose.idle;
  Duration? _animationEnd, _bubbleEnd, _lastTask;
  String? _lastTaskId;
  final Map<CompanionEvent, Pose> _pending = {};
  bool visible = true;

  void restore(Pose pose, Duration now) {
    _steady = pose;
    _pending.clear();
    _animationEnd = null;
    _bubbleEnd = null;
    _publish(Reaction(pose, startedAt: now));
  }

  void synchronizeSteady(Pose pose, Duration now) {
    _setSteady(pose, now);
  }

  void hide() {
    visible = false;
    clearDialogue();
  }

  void clearDialogue() {
    _bubbleEnd = null;
    if (current.line != null) {
      _publish(Reaction(current.pose, startedAt: current.startedAt));
    }
  }

  void show(Duration now, Preferences settings) {
    if (visible) return;
    advance(now, settings);
    visible = true;
    if (_steady == Pose.idle || _steady == Pose.sleepy) {
      emit(CompanionEvent.userReturned, now, settings);
    }
  }

  void emit(
    CompanionEvent event,
    Duration now,
    Preferences settings, {
    String? id,
  }) {
    advance(now, settings);
    if (event == CompanionEvent.focusSoon && _steady != Pose.focus) return;
    if (id != null && !_seen.add((event, id))) return;
    if (_seen.length > 256) _seen.remove(_seen.first);

    switch (event) {
      case CompanionEvent.focusStart:
        _clearStaleTimerReaction();
        _setSteady(Pose.focus, now, cause: event, settings: settings);
      case CompanionEvent.focusSoon:
        if (_steady == Pose.focus && settings.departures) {
          _request(Pose.preparingToLeave, event, now, settings, queue: true);
        }
      case CompanionEvent.focusEnd:
        _clearStaleTimerReaction();
        _setSteady(Pose.waiting, now);
        if (settings.departures) {
          _request(Pose.leaving, event, now, settings, queue: true);
        }
      case CompanionEvent.breakStart:
        _clearStaleTimerReaction();
        _setSteady(Pose.waiting, now);
        _request(Pose.happy, event, now, settings, queue: true);
      case CompanionEvent.breakEnd:
        _setSteady(Pose.idle, now);
        _request(Pose.happy, event, now, settings);
      case CompanionEvent.pause:
        _clearStaleTimerReaction();
        _setSteady(Pose.waiting, now, cause: event, settings: settings);
      case CompanionEvent.reset:
        _clearStaleTimerReaction();
        _setSteady(Pose.idle, now, cause: event, settings: settings);
      case CompanionEvent.taskDone:
        final prior = _lastTask;
        final burst =
            prior != null &&
            now - prior <= const Duration(seconds: 45) &&
            id != _lastTaskId;
        _lastTask = burst ? null : now;
        _lastTaskId = id;
        _request(
          burst ? Pose.dance : Pose.happy,
          burst ? CompanionEvent.dance : event,
          now,
          settings,
        );
      case CompanionEvent.achievement:
        // A task's acknowledgement plays first. The earned badge follows it.
        _request(
          Pose.celebrate,
          event,
          now,
          settings,
          queue: true,
          waitForCurrent:
              current.pose == Pose.happy || current.pose == Pose.leaving,
        );
      case CompanionEvent.dance:
        if (_steady != Pose.focus) _request(Pose.dance, event, now, settings);
      case CompanionEvent.procrastinate:
        if (_steady == Pose.idle) _request(Pose.annoyed, event, now, settings);
      case CompanionEvent.sleepy:
        if (_steady == Pose.idle) {
          _setSteady(Pose.sleepy, now, cause: event, settings: settings);
        }
      case CompanionEvent.userReturned:
        if (_steady == Pose.idle || _steady == Pose.sleepy) {
          _setSteady(Pose.idle, now);
          _request(Pose.comeback, event, now, settings);
        }
      case CompanionEvent.tapped:
        if (_steady == Pose.sleepy) {
          emit(CompanionEvent.userReturned, now, settings);
        } else if (_steady == Pose.focus) {
          _say(event, now, settings, context: CompanionEvent.focusTap);
        } else if (_animationEnd == null) {
          final tap = _random.nextInt(3);
          if (tap == 0) {
            _request(Pose.dance, CompanionEvent.dance, now, settings);
          } else if (tap == 1) {
            _request(Pose.annoyed, event, now, settings);
          } else {
            _say(event, now, settings);
          }
        }
      case CompanionEvent.idle:
      case CompanionEvent.taskCreated:
      case CompanionEvent.hovered:
        _say(event, now, settings);
      case CompanionEvent.focusTap:
        break;
    }
  }

  void _clearStaleTimerReaction() {
    _pending.remove(CompanionEvent.focusSoon);
    _pending.remove(CompanionEvent.focusEnd);
    _pending.remove(CompanionEvent.breakStart);
    if (current.pose == Pose.preparingToLeave) _animationEnd = null;
  }

  void _setSteady(
    Pose pose,
    Duration now, {
    CompanionEvent? cause,
    Preferences? settings,
  }) {
    _steady = pose;
    if (_animationEnd != null) return;
    final line = cause == null ? null : _line(cause, now, settings!);
    final started = current.pose == pose ? current.startedAt : now;
    _publish(
      Reaction(pose, line: line, startedAt: started),
      cause: cause,
    );
  }

  void _say(
    CompanionEvent event,
    Duration now,
    Preferences settings, {
    CompanionEvent? context,
  }) {
    if (_animationEnd != null) return;
    final line = _line(context ?? event, now, settings);
    if (line != null) {
      _publish(
        Reaction(current.pose, line: line, startedAt: current.startedAt),
      );
    }
  }

  void _request(
    Pose pose,
    CompanionEvent cause,
    Duration now,
    Preferences settings, {
    bool queue = false,
    bool waitForCurrent = false,
  }) {
    if (!visible) return;
    final target = animations[pose];
    final active = animations[current.pose];
    if (_animationEnd != null &&
        (waitForCurrent ||
            !active.interruptible ||
            active.priority >= target.priority)) {
      if (queue) _pending[cause] = pose;
      return;
    }
    _animationEnd = now + animations.durationFor(pose);
    final line = _line(cause, now, settings);
    _publish(
      Reaction(pose, line: line, startedAt: now),
      cause: cause,
    );
  }

  String? _line(CompanionEvent event, Duration now, Preferences settings) {
    if (!visible) return null;
    final essential = switch (event) {
      CompanionEvent.taskDone ||
      CompanionEvent.achievement ||
      CompanionEvent.focusStart ||
      CompanionEvent.focusSoon ||
      CompanionEvent.focusEnd ||
      CompanionEvent.breakStart ||
      CompanionEvent.breakEnd => true,
      _ => false,
    };
    final line = _dialogue.choose(event, now, settings, essential: essential);
    if (line != null) _bubbleEnd = now + animations.bubbleDuration;
    return line;
  }

  void advance(Duration now, Preferences settings) {
    final deadline = _animationEnd;
    if (deadline != null && now >= deadline) {
      final finished = current.pose;
      _animationEnd = null;
      onCompleted?.call(finished);
      final fresh = now - deadline <= const Duration(seconds: 2);
      if (_pending.isNotEmpty && fresh && visible) {
        final pending = _pending.entries.reduce(
          (current, next) =>
              animations[current.value].priority >=
                  animations[next.value].priority
              ? current
              : next,
        );
        _pending.remove(pending.key);
        _request(pending.value, pending.key, now, settings);
      } else {
        _pending.clear();
        final line = _bubbleEnd != null && now < _bubbleEnd!
            ? current.line
            : null;
        _publish(Reaction(_steady, line: line, startedAt: now));
      }
    }
    if (_bubbleEnd != null && now >= _bubbleEnd!) clearDialogue();
  }

  void _publish(Reaction next, {CompanionEvent? cause}) {
    final previous = current;
    if (cause == null &&
        previous.pose == next.pose &&
        previous.line == next.line &&
        previous.startedAt == next.startedAt) {
      return;
    }
    current = next;
    onTransition?.call(previous, next, cause);
  }
}
