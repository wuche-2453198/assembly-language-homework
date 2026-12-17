if(NOT scan_neon)
  message(FATAL_ERROR "ScanLite.app requires native macOS arm64")
endif()
if(NOT CMAKE_OSX_DEPLOYMENT_TARGET OR CMAKE_OSX_DEPLOYMENT_TARGET VERSION_LESS "14.0")
  message(FATAL_ERROR "Configure the app with -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0 or newer")
endif()
find_program(SWIFTC swiftc REQUIRED)
find_program(SWIFT swift REQUIRED)
find_program(ICONUTIL iconutil REQUIRED)
find_program(CODESIGN codesign REQUIRED)

# Use swiftc directly so the project still builds with the Unix Makefiles generator.
set(contents "${CMAKE_BINARY_DIR}/ScanLite.app/Contents")
set(resources "${contents}/Resources")
set(binary "${contents}/MacOS/ScanLite")
set(bridge "${PROJECT_SOURCE_DIR}/include/scanlite/scanlite_c.h")
set(page "${CMAKE_CURRENT_SOURCE_DIR}/ScanPage.swift")
set(batch "${CMAKE_CURRENT_SOURCE_DIR}/Batch.swift" "${CMAKE_CURRENT_SOURCE_DIR}/Workspace.swift"
          "${CMAKE_CURRENT_SOURCE_DIR}/ScanPDF.swift")
set(list_view "${CMAKE_CURRENT_SOURCE_DIR}/PageList.swift")
set(editor "${CMAKE_CURRENT_SOURCE_DIR}/CornerEditor.swift")
set(inspector "${CMAKE_CURRENT_SOURCE_DIR}/Inspector.swift")
set(cache "${CMAKE_CURRENT_BINARY_DIR}/ModuleCache")
set(swift_args -swift-version 6 -target arm64-apple-macosx${CMAKE_OSX_DEPLOYMENT_TARGET}
    -module-cache-path "${cache}" -import-objc-header "${bridge}"
    -O "${page}" ${batch} $<TARGET_FILE:scanlite_core> -lc++ -framework CoreGraphics -framework ImageIO -framework Accelerate)
set(fixture "${PROJECT_SOURCE_DIR}/demo/workbook.jpg")
configure_file(Info.plist.in Info.plist @ONLY)
add_custom_command(OUTPUT "${CMAKE_CURRENT_BINARY_DIR}/ScanLite.icns"
  COMMAND "${SWIFT}" -module-cache-path "${cache}" "${CMAKE_CURRENT_SOURCE_DIR}/MakeIcon.swift" ScanLite.iconset
  COMMAND "${ICONUTIL}" -c icns ScanLite.iconset
  DEPENDS MakeIcon.swift VERBATIM)

add_custom_command(OUTPUT "${binary}" "${contents}/Info.plist" "${resources}/ScanLite.icns" "${resources}/workbook.jpg"
  COMMAND "${CMAKE_COMMAND}" -E make_directory "${contents}/MacOS" "${resources}"
  COMMAND "${CMAKE_COMMAND}" -E copy_if_different Info.plist "${contents}/Info.plist"
  COMMAND "${CMAKE_COMMAND}" -E copy_if_different ScanLite.icns "${resources}/ScanLite.icns"
  COMMAND "${CMAKE_COMMAND}" -E copy_if_different "${fixture}" "${resources}/workbook.jpg"
  COMMAND "${SWIFTC}" ${swift_args} "${CMAKE_CURRENT_SOURCE_DIR}/ScanLite.swift" "${editor}" "${inspector}" "${list_view}" -o "${binary}"
  COMMAND "${CODESIGN}" --force --sign - "${CMAKE_BINARY_DIR}/ScanLite.app"
  DEPENDS scanlite_core "${bridge}" "${page}" ${batch} "${list_view}" "${editor}" "${inspector}" ScanLite.swift "${fixture}" Info.plist ScanLite.icns
  VERBATIM)
add_custom_target(scanlite_app ALL DEPENDS "${binary}" "${contents}/Info.plist"
                  "${resources}/ScanLite.icns" "${resources}/workbook.jpg")

if(BUILD_TESTING)
  set(test_source "${PROJECT_SOURCE_DIR}/tests/test_app.swift")
  set(test_binary "${CMAKE_CURRENT_BINARY_DIR}/test_app")
  add_custom_command(OUTPUT "${test_binary}"
    COMMAND "${SWIFTC}" ${swift_args} "${test_source}" -o "${test_binary}"
    DEPENDS scanlite_core "${bridge}" "${page}" ${batch} "${test_source}" VERBATIM)
  add_custom_target(scanlite_app_test ALL DEPENDS "${test_binary}")
  set(batch_source "${PROJECT_SOURCE_DIR}/tests/test_batch.swift")
  set(batch_binary "${CMAKE_CURRENT_BINARY_DIR}/test_batch")
  add_custom_command(OUTPUT "${batch_binary}"
    COMMAND "${SWIFTC}" ${swift_args} "${batch_source}" -o "${batch_binary}"
    DEPENDS scanlite_core "${bridge}" "${page}" ${batch} "${batch_source}" VERBATIM)
  add_custom_target(scanlite_batch_test ALL DEPENDS "${batch_binary}")
  add_test(NAME scanlite_batch COMMAND "${batch_binary}" "${fixture}")
  add_test(NAME scanlite_app_bridge COMMAND "${test_binary}" "${resources}/workbook.jpg" $<TARGET_FILE:scanlite>)
  add_test(NAME scanlite_app_signature COMMAND "${CODESIGN}" --verify --strict "${CMAKE_BINARY_DIR}/ScanLite.app")
endif()
