#include "handwriting.h"

#include <flutter/standard_method_codec.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Foundation.Numerics.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.UI.Input.Inking.h>

#include <algorithm>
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

// Starts and ends on the window's own thread, and does not block it.
winrt::fire_and_forget Read(std::vector<std::vector<double>> strokes,
                            Result result) {
  try {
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
          winrt::single_threaded_vector<InkPoint>(std::move(points)),
          winrt::Windows::Foundation::Numerics::float3x2::identity()));
    }

    InkRecognizerContainer recognizers;
    if (page.GetStrokes().Size() == 0 ||
        recognizers.GetRecognizers().Size() == 0) {
      result->Success();
      co_return;
    }
    const auto words =
        co_await recognizers.RecognizeAsync(page, InkRecognitionTarget::All);
    std::string text;
    for (const InkRecognitionResult& word : words) {
      const auto candidates = word.GetTextCandidates();
      if (candidates.Size() == 0) {
        continue;
      }
      if (!text.empty()) {
        text += ' ';
      }
      text += winrt::to_string(candidates.GetAt(0));
    }
    if (text.empty()) {
      result->Success();
    } else {
      result->Success(EncodableValue(text));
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
