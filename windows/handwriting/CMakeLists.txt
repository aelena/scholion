# Reads handwriting with the recogniser that is part of Windows. A library of
# its own, which the app loads when it is first needed: without it the app
# starts and works, and only offers no words for handwriting.
add_library(scholion_handwriting SHARED
  "handwriting.cpp"
  "handwriting.rc"
)
apply_standard_settings(scholion_handwriting)

# Waiting for Windows without blocking a thread needs coroutines.
target_compile_features(scholion_handwriting PRIVATE cxx_std_20)
target_compile_definitions(scholion_handwriting PRIVATE "NOMINMAX")
target_compile_definitions(scholion_handwriting PRIVATE
  "FLUTTER_VERSION=\"${FLUTTER_VERSION}\""
  "FLUTTER_VERSION_MAJOR=${FLUTTER_VERSION_MAJOR}"
  "FLUTTER_VERSION_MINOR=${FLUTTER_VERSION_MINOR}"
  "FLUTTER_VERSION_PATCH=${FLUTTER_VERSION_PATCH}"
  "FLUTTER_VERSION_BUILD=${FLUTTER_VERSION_BUILD}"
)
target_link_libraries(scholion_handwriting PRIVATE "windowsapp.lib")
