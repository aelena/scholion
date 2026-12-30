// Called from lib/features/reading/handwriting.dart. Every call returns at
// once, and answers once, from a thread of Windows.

#include <windows.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Foundation.Numerics.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.UI.Input.Inking.h>

#include <algorithm>
#include <chrono>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <string>
#include <utility>
#include <vector>

// Gets UTF-8 text to be released with scholion_handwriting_free, or null when
// there is none.
using Done = void (*)(char* text);

namespace {

using namespace winrt::Windows::UI::Input::Inking;
using Strokes = std::vector<std::vector<InkPoint>>;

void Answer(Done done, const std::wstring& text) {
  char* copy = nullptr;
  if (!text.empty()) {
    const std::string utf8 = winrt::to_string(text);
    copy = static_cast<char*>(std::malloc(utf8.size() + 1));
    if (copy) {
      std::memcpy(copy, utf8.c_str(), utf8.size() + 1);
    }
  }
  done(copy);
}

// Holds on to a recogniser for a while.
winrt::fire_and_forget ReleaseLater(InkRecognizerContainer recognizers) {
  co_await winrt::resume_after(std::chrono::seconds(5));
}

// The recogniser of one reading, released a while after its end. Windows still
// uses it for a moment after it has handed over the words, and crashes when it
// is gone by then. For the same reason every reading has its own: a second one
// would get into the way of the first being finished.
struct OneReading {
  InkRecognizerContainer recognizers;
  ~OneReading() { ReleaseLater(recognizers); }
};

winrt::fire_and_forget Languages(Done done) {
  std::wstring names;
  try {
    co_await winrt::resume_background();
    for (const InkRecognizer& recognizer :
         InkRecognizerContainer().GetRecognizers()) {
      if (!names.empty()) {
        names += L'\n';
      }
      names += recognizer.Name();
    }
  } catch (const winrt::hresult_error&) {
    names.clear();
  }
  Answer(done, names);
}

winrt::fire_and_forget Read(Strokes strokes, Done done) {
  std::wstring text;
  try {
    // On the window's own thread the recogniser blocks for good, and the app
    // with it.
    co_await winrt::resume_background();

    InkStrokeBuilder builder;
    InkStrokeContainer page;
    for (std::vector<InkPoint>& points : strokes) {
      if (points.empty()) {
        continue;
      }
      page.AddStroke(builder.CreateStrokeFromInkPoints(
          winrt::multi_threaded_vector<InkPoint>(std::move(points)),
          winrt::Windows::Foundation::Numerics::float3x2::identity()));
    }

    const OneReading own;
    if (page.GetStrokes().Size() > 0 &&
        own.recognizers.GetRecognizers().Size() > 0) {
      const auto words = co_await own.recognizers.RecognizeAsync(
          page, InkRecognitionTarget::All);
      // Lets Windows finish the call that brought the words.
      co_await winrt::resume_background();
      for (const InkRecognitionResult& word : words) {
        // Each word as its best guess.
        const auto candidates = word.GetTextCandidates();
        if (candidates.Size() == 0) {
          continue;
        }
        if (!text.empty()) {
          text += L' ';
        }
        text += candidates.GetAt(0);
      }
    }
  } catch (const winrt::hresult_error&) {
    text.clear();
  }
  Answer(done, text);
}

}  // namespace

// The names of the installed recognisers, one on each line.
extern "C" __declspec(dllexport) void scholion_handwriting_languages(
    Done done) {
  Languages(done);
}

// The words in some strokes. The [values] are x, y and pressure for every
// point, in 96ths of an inch, and the [counts] how many points each stroke has.
extern "C" __declspec(dllexport) void scholion_handwriting_read(
    const double* values, const int32_t* counts, int32_t stroke_count,
    Done done) {
  Strokes strokes;
  try {
    for (int32_t i = 0; i < stroke_count; i++) {
      std::vector<InkPoint> points;
      for (int32_t j = 0; j < counts[i]; j++, values += 3) {
        points.emplace_back(
            winrt::Windows::Foundation::Point(static_cast<float>(values[0]),
                                              static_cast<float>(values[1])),
            std::clamp(static_cast<float>(values[2]), 0.0f, 1.0f));
      }
      strokes.push_back(std::move(points));
    }
  } catch (const winrt::hresult_error&) {
    done(nullptr);
    return;
  }
  Read(std::move(strokes), done);
}

extern "C" __declspec(dllexport) void scholion_handwriting_free(char* text) {
  std::free(text);
}
