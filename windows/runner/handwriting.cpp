#include "handwriting.h"

#include <flutter/standard_method_codec.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Foundation.Numerics.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.UI.Input.Inking.h>

#include <algorithm>
#include <chrono>
#include <string>
#include <utility>
#include <variant>
#include <vector>

namespace {

using flutter::EncodableList;
using flutter::EncodableValue;
using Result = std::unique_ptr<flutter::MethodResult<EncodableValue>>;
using namespace winrt::Windows::UI::Input::Inking;

constexpr char kFailed[] = "failed";

void Fail(const Result& result, const winrt::hresult_error& error) {
  result->Error(kFailed, winrt::to_string(error.message()),
                EncodableValue(static_cast<int32_t>(error.code())));
}

void Languages(Result result) {
  try {
    EncodableList names;
    for (const InkRecognizer& recognizer :
         InkRecognizerContainer().GetRecognizers()) {
      names.emplace_back(winrt::to_string(recognizer.Name()));
    }
    result->Success(EncodableValue(std::move(names)));
  } catch (const winrt::hresult_error& error) {
    Fail(result, error);
  }
}

// Holds on to a recogniser for a while.
winrt::fire_and_forget ReleaseLater(InkRecognizerContainer recognizers) {
  co_await winrt::resume_after(std::chrono::seconds(5));
}

// The recogniser of one reading, released a while after its end. Windows still uses it for a
// moment after it has handed over the words, and crashes when it is gone by
// then. For the same reason every reading has its own: a second one would get
// into the way of the first being finished.
struct OneReading {
  InkRecognizerContainer recognizers;
  ~OneReading() { ReleaseLater(recognizers); }
};

// The words in the strokes, each as its best guess.
winrt::Windows::Foundation::IAsyncOperation<winrt::hstring> Recognize(
    std::vector<std::vector<double>> strokes) {
  // On the window's own thread the recogniser blocks for good, and the app
  // with it.
  co_await winrt::resume_background();

  InkStrokeBuilder builder;
  InkStrokeContainer page;
  for (const std::vector<double>& stroke : strokes) {
    std::vector<InkPoint> points;
    for (size_t i = 0; i + 2 < stroke.size(); i += 3) {
      points.emplace_back(
          winrt::Windows::Foundation::Point(static_cast<float>(stroke[i]),
                                            static_cast<float>(stroke[i + 1])),
          std::clamp(static_cast<float>(stroke[i + 2]), 0.0f, 1.0f));
    }
    if (points.empty()) {
      continue;
    }
    page.AddStroke(builder.CreateStrokeFromInkPoints(
        winrt::multi_threaded_vector<InkPoint>(std::move(points)),
        winrt::Windows::Foundation::Numerics::float3x2::identity()));
  }

  std::wstring text;
  const OneReading own;
  if (page.GetStrokes().Size() > 0 &&
      own.recognizers.GetRecognizers().Size() > 0) {
    const auto words = co_await own.recognizers.RecognizeAsync(
        page, InkRecognitionTarget::All);
    // Lets Windows finish the call that brought the words.
    co_await winrt::resume_background();
    for (const InkRecognitionResult& word : words) {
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
  co_return winrt::hstring(text);
}

// Answers on the window's own thread, where it is called, and does not block
// it.
winrt::fire_and_forget Read(std::vector<std::vector<double>> strokes,
                            Result result) {
  try {
    const winrt::hstring text = co_await Recognize(std::move(strokes));
    if (text.empty()) {
      result->Success();
    } else {
      result->Success(EncodableValue(winrt::to_string(text)));
    }
  } catch (const winrt::hresult_error& error) {
    Fail(result, error);
  }
}

void OnCall(const flutter::MethodCall<EncodableValue>& call, Result result) {
  if (call.method_name() == "languages") {
    Languages(std::move(result));
  } else if (call.method_name() == "read") {
    std::vector<std::vector<double>> strokes;
    if (const auto* list = std::get_if<EncodableList>(call.arguments())) {
      for (const EncodableValue& stroke : *list) {
        if (const auto* points = std::get_if<std::vector<double>>(&stroke)) {
          strokes.push_back(*points);
        }
      }
    }
    Read(std::move(strokes), std::move(result));
  } else {
    result->NotImplemented();
  }
}

}  // namespace

std::unique_ptr<flutter::MethodChannel<EncodableValue>>
CreateHandwritingChannel(flutter::BinaryMessenger* messenger) {
  auto channel = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      messenger, "io.github.aelena.scholion/handwriting",
      &flutter::StandardMethodCodec::GetInstance());
  channel->SetMethodCallHandler(
      [](const auto& call, auto result) { OnCall(call, std::move(result)); });
  return channel;
}
