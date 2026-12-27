#ifndef RUNNER_HANDWRITING_H_
#define RUNNER_HANDWRITING_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>

#include <memory>

// Reads handwriting with the recogniser that is part of Windows, on this PC.
// It knows the languages whose handwriting the user has installed.
//
// Methods, of lib/features/reading/handwriting.dart:
//   languages: the names of the installed recognisers.
//   read: a list of strokes, each a Float64List of x, y and pressure for every
//     point, in 96ths of an inch. Returns the words, or null for none.
std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
CreateHandwritingChannel(flutter::BinaryMessenger* messenger);

#endif  // RUNNER_HANDWRITING_H_
