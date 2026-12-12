//
//  PomodoroCard.swift
//  ScreenTimeAppIOS
//

import SwiftUI

struct PomodoroCard: View {
  let timer: PomodoroTimerModel

  var body: some View {
    Group {
      if timer.isSessionActive {
        cardContainer {
          activeContent
        }
        .aspectRatio(1, contentMode: .fit)
      } else {
        cardContainer {
          idleContent
        }
      }
    }
    .padding(.horizontal)
    .animation(.easeInOut(duration: 0.25), value: timer.isSessionActive)
  }

  private var idleContent: some View {
    VStack(alignment: .leading, spacing: 16) {
      VStack(alignment: .leading, spacing: 6) {
        Label("Pomodoro Timer", systemImage: "timer")
          .font(.title2.bold())

        Text("Choose a focus rhythm. Each break starts when you're ready.")
          .font(.subheadline)
      }

      HStack(spacing: 12) {
        ForEach(PomodoroPreset.allCases) { preset in
          presetButton(preset)
        }
      }

      Button("Start Focus") {
        timer.start()
      }
      .buttonStyle(PomodoroPrimaryButtonStyle())
    }
  }

  private var activeContent: some View {
    VStack(spacing: 14) {
      HStack {
        Text("Pomodoro")
          .font(.headline)

        Spacer()

        Text("Cycle \(timer.cycleNumber)")
          .font(.subheadline.weight(.semibold))
      }

      Spacer(minLength: 0)

      timerDisplay

      Spacer(minLength: 0)

      activeControls
    }
  }

  @ViewBuilder
  private var timerDisplay: some View {
    if timer.isCountingDown {
      TimelineView(.periodic(from: .now, by: 1)) { context in
        circularTimer(at: context.date)
      }
    } else {
      completedPhaseDisplay
    }
  }

  private func circularTimer(at date: Date) -> some View {
    ZStack {
      Circle()
        .stroke(AppTheme.cardButtonBackgroundColor.opacity(0.45), lineWidth: 14)

      Circle()
        .trim(from: 0, to: timer.remainingProgress(at: date))
        .stroke(
          AppTheme.textOnYellowColor,
          style: StrokeStyle(lineWidth: 14, lineCap: .round)
        )
        .rotationEffect(.degrees(-90))

      VStack(spacing: 6) {
        Text(timer.phaseTitle)
          .font(.headline)

        Text(formattedTime(timer.remainingSeconds(at: date)))
          .font(.system(size: 42, weight: .bold, design: .rounded))
          .monospacedDigit()

        Text(timer.selectedPreset.title)
          .font(.caption.weight(.semibold))
      }
      .multilineTextAlignment(.center)
    }
    .frame(maxWidth: 210, maxHeight: 210)
    .aspectRatio(1, contentMode: .fit)
    .accessibilityElement(children: .combine)
    .accessibilityLabel(
      "\(timer.phaseTitle), \(formattedTime(timer.remainingSeconds(at: date))) remaining")
  }

  private var completedPhaseDisplay: some View {
    ZStack {
      Circle()
        .stroke(AppTheme.cardButtonBackgroundColor.opacity(0.45), lineWidth: 14)

      VStack(spacing: 10) {
        Image(systemName: "checkmark")
          .font(.system(size: 38, weight: .bold))

        Text(timer.phaseTitle)
          .font(.title3.bold())

        Text(completedPhaseMessage)
          .font(.caption)
          .multilineTextAlignment(.center)
      }
      .padding(24)
    }
    .frame(maxWidth: 210, maxHeight: 210)
    .aspectRatio(1, contentMode: .fit)
  }

  @ViewBuilder
  private var activeControls: some View {
    switch timer.state {
    case .focusComplete:
      HStack(spacing: 12) {
        stopButton

        Button("Start Break") {
          timer.startBreak()
        }
        .buttonStyle(PomodoroPrimaryButtonStyle())
      }

    case .restComplete:
      HStack(spacing: 12) {
        stopButton

        Button("Start Focus") {
          timer.start()
        }
        .buttonStyle(PomodoroPrimaryButtonStyle())
      }

    case .focusing, .resting:
      stopButton

    case .idle:
      EmptyView()
    }
  }

  private var stopButton: some View {
    Button("Stop") {
      timer.stop()
    }
    .buttonStyle(PomodoroSecondaryButtonStyle())
  }

  private func presetButton(_ preset: PomodoroPreset) -> some View {
    let isSelected = timer.selectedPreset == preset
    let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)

    return Button {
      timer.selectPreset(preset)
    } label: {
      VStack(spacing: 3) {
        Text("\(preset.focusMinutes) min")
          .font(.headline)

        Text("\(preset.breakMinutes) min break")
          .font(.caption)
      }
      .frame(maxWidth: .infinity, minHeight: 58)
      .foregroundStyle(
        isSelected
          ? AppTheme.textOnYellowColor
          : AppTheme.cardButtonForegroundColor
      )
      .background(
        isSelected
          ? AppTheme.cardBackgroundColor
          : AppTheme.cardButtonBackgroundColor,
        in: shape
      )
      .overlay {
        shape.strokeBorder(
          isSelected ? AppTheme.borderColor : .clear,
          lineWidth: 2
        )
      }
    }
    .buttonStyle(.plain)
    .accessibilityLabel("\(preset.focusMinutes) minute focus, \(preset.breakMinutes) minute break")
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }

  private func cardContainer<Content: View>(
    @ViewBuilder content: () -> Content
  ) -> some View {
    content()
      .foregroundStyle(AppTheme.textOnYellowColor)
      .padding(20)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(AppTheme.cardBackgroundColor)
      .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
      .shadow(color: Color.black.opacity(0.1), radius: 10, x: 0, y: 5)
  }

  private var completedPhaseMessage: String {
    switch timer.state {
    case .focusComplete:
      "Start your break when you're ready."
    case .restComplete:
      "Start the next focus when you're ready."
    case .idle, .focusing, .resting:
      ""
    }
  }

  private func formattedTime(_ totalSeconds: Int) -> String {
    String(format: "%02d:%02d", totalSeconds / 60, totalSeconds % 60)
  }
}

private struct PomodoroPrimaryButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.headline)
      .frame(maxWidth: .infinity, minHeight: 48)
      .background(AppTheme.cardButtonBackgroundColor)
      .foregroundStyle(AppTheme.cardButtonForegroundColor)
      .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
      .opacity(configuration.isPressed ? 0.75 : 1)
  }
}

private struct PomodoroSecondaryButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.headline)
      .frame(maxWidth: .infinity, minHeight: 48)
      .foregroundStyle(AppTheme.textOnYellowColor)
      .background(
        RoundedRectangle(cornerRadius: 14, style: .continuous)
          .strokeBorder(AppTheme.textOnYellowColor, lineWidth: 1.5)
      )
      .opacity(configuration.isPressed ? 0.75 : 1)
  }
}

#Preview("Idle") {
  ZStack {
    AppTheme.appBackgroundColor.ignoresSafeArea()
    PomodoroCard(timer: PomodoroTimerModel())
  }
}
