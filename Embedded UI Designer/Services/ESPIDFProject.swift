import Foundation

enum ESPIDFProject {
    static func files(filename: String, display: DisplaySettings,
                      options: ESPIDFProjectOptions) throws -> [(String, String)] {
        guard ESPIDFProjectOptions.buttonRange.contains(options.buttonCount) else {
            throw CocoaError(.fileWriteUnknown, userInfo: [
                NSLocalizedDescriptionKey: "The number of buttons is out of range."
            ])
        }

        var delimiter = "="
        while filename.contains("]\(delimiter)]") {
            delimiter += "="
        }

        let yaml = "[\(delimiter)[\(filename)]\(delimiter)]"
        let gpio = options.buttonCount > 0 ? " esp_driver_gpio" : ""
        let component = #"""
        idf_component_register(SRCS "main.cpp" PRIV_REQUIRES esp_timer\#(gpio))

        set(layout_filename \#(yaml))
        set(layout "${PROJECT_DIR}/${layout_filename}")
        string(REPLACE ";" "\\;" layout_dependency "${layout}")
        set(generator "${PROJECT_DIR}/generate_lvgl.py")
        set(output "${CMAKE_CURRENT_BINARY_DIR}/generated")
        idf_build_get_property(python PYTHON)

        file(GLOB_RECURSE layout_assets CONFIGURE_DEPENDS LIST_DIRECTORIES false
            "${PROJECT_DIR}/assets/*" "${PROJECT_DIR}/../assets/*")
        # Track removals as well as changes to individual asset files.
        set(asset_list "${CMAKE_CURRENT_BINARY_DIR}/layout-assets.txt")
        file(GENERATE OUTPUT "${asset_list}" CONTENT "${layout_assets}")

        add_custom_command(
            OUTPUT "${output}/lvgl_layout.inc" "${output}/lvgl_images.h" "${output}/lvgl_images.cpp"
            COMMAND "${python}" "${generator}" "${layout}" "${output}/lvgl_layout.inc"
            DEPENDS "${generator}" "${layout_dependency}" "${asset_list}" ${layout_assets}
            COMMENT "Generating LVGL layout and images"
            VERBATIM)
        add_custom_target(generate_designer_ui
            DEPENDS "${output}/lvgl_layout.inc" "${output}/lvgl_images.h" "${output}/lvgl_images.cpp")
        add_dependencies(${COMPONENT_LIB} generate_designer_ui)
        target_sources(${COMPONENT_LIB} PRIVATE "${output}/lvgl_images.cpp")
        target_include_directories(${COMPONENT_LIB} PRIVATE "${output}")
        """#

        var files = [
            ("CMakeLists.txt", #"""
            cmake_minimum_required(VERSION 3.22)
            include($ENV{IDF_PATH}/tools/cmake/project.cmake)
            project(designer_firmware)
            """#),
            ("sdkconfig.defaults", "CONFIG_ESP_MAIN_TASK_STACK_SIZE=8192"),
            ("requirements.txt", "PyYAML\nPillow"),
            ("main/CMakeLists.txt", component),
            ("main/idf_component.yml", """
            dependencies:
              idf: ">=5.5"
              lvgl/lvgl: "^9.3.0"
            """),
            ("main/main.cpp", entryPoint(options: options)),
            ("main/display.hpp", displayHeader(width: display.width, height: display.height)),
            ("README.md", readme(options: options))
        ]

        if options.touchScreen {
            files.append(("main/touch_screen.hpp", touchHeader))
        }
        if options.buttonCount > 0 {
            files.append(("main/buttons.hpp", buttonHeader(count: options.buttonCount)))
        }

        return files.map { ($0.0, $0.1 + "\n") }
    }

    private static func entryPoint(options: ESPIDFProjectOptions) -> String {
        let touchInclude = options.touchScreen ? "\n#include \"touch_screen.hpp\"" : ""
        let buttonInclude = options.buttonCount > 0 ? "\n#include \"buttons.hpp\"" : ""
        let touchSetup = options.touchScreen ? "\n    static TouchScreen touch;\n    touch.begin(display.handle());" : ""
        let buttonSetup = options.buttonCount > 0 ? "\n    static Buttons buttons;\n    ESP_ERROR_CHECK(buttons.begin());" : ""
        let buttonPoll = options.buttonCount > 0 ? "\n        buttons.poll();" : ""

        return """
        #include <string>
        #include <unordered_map>

        #include "esp_err.h"
        #include "esp_log.h"
        #include "esp_timer.h"
        #include "freertos/FreeRTOS.h"
        #include "freertos/task.h"
        #include "display.hpp"
        #include "lvgl_images.h"\(touchInclude)\(buttonInclude)

        static uint32_t milliseconds()
        {
            return static_cast<uint32_t>(esp_timer_get_time() / 1000);
        }

        static void load_ui()
        {
            static std::unordered_map<std::string, lv_obj_t *> objects_;
            static std::unordered_map<std::string, lv_obj_t *> pages_;
            [[maybe_unused]] bool update_when_idle_ = true;
        #include "lvgl_layout.inc"
        }

        extern "C" void app_main()
        {
            lv_init();
            lv_tick_set_cb(milliseconds);

            static Display display;
            display.begin();\(touchSetup)\(buttonSetup)
            load_ui();
            ESP_LOGI("designer_ui", "LVGL layout loaded");

            while (true) {\(buttonPoll)
                lv_timer_handler();
                vTaskDelay(1);
            }
        }
        """
    }

    private static func displayHeader(width: Int, height: Int) -> String {
        return """
        #pragma once
        #include "lvgl.h"

        class Display {
        public:
            void begin()
            {
                // Initialize your board's display controller and backlight here.
                display_ = lv_display_create(width, height);
                lv_display_set_color_format(display_, LV_COLOR_FORMAT_RGB565);
                lv_display_set_buffers(display_, pixels_, nullptr, sizeof(pixels_),
                                       LV_DISPLAY_RENDER_MODE_PARTIAL);
                lv_display_set_flush_cb(display_, flush);
            }

            lv_display_t *handle() const { return display_; }

        private:
            static constexpr int width = \(width);
            static constexpr int height = \(height);
            lv_display_t *display_ = nullptr;
            alignas(4) uint16_t pixels_[width * 4] = {};

            static void flush(lv_display_t *display, const lv_area_t *area, uint8_t *pixels)
            {
                // Send this RGB565 rectangle to your panel. For DMA, signal ready
                // from the transfer completion callback instead.
                (void)area;
                (void)pixels;
                lv_display_flush_ready(display);
            }
        };
        """
    }

    private static let touchHeader = """
    #pragma once
    #include "lvgl.h"

    class TouchScreen {
    public:
        void begin(lv_display_t *display)
        {
            // Initialize your board's touch controller here.
            auto *input = lv_indev_create();
            lv_indev_set_type(input, LV_INDEV_TYPE_POINTER);
            lv_indev_set_display(input, display);
            lv_indev_set_read_cb(input, read);
        }

    private:
        static void read(lv_indev_t *, lv_indev_data_t *data)
        {
            // Read the controller and populate data->point in display coordinates.
            // Report LV_INDEV_STATE_PRESSED while a contact is active.
            data->state = LV_INDEV_STATE_RELEASED;
        }
    };
    """

    private static func buttonHeader(count: Int) -> String {
        let pins = Array(repeating: "GPIO_NUM_NC", count: count).joined(separator: ",\n        ")

        return """
        #pragma once
        #include <array>
        #include <cstddef>
        #include "driver/gpio.h"
        #include "esp_log.h"

        class Buttons {
        public:
            esp_err_t begin()
            {
                for (auto pin : pins_) {
                    if (pin == GPIO_NUM_NC) {
                        continue;
                    }
                    if (!GPIO_IS_VALID_GPIO(pin)) {
                        return ESP_ERR_INVALID_ARG;
                    }

                    gpio_config_t config = {};
                    config.pin_bit_mask = 1ULL << pin;
                    config.mode = GPIO_MODE_INPUT;
                    config.pull_up_en = GPIO_PULLUP_ENABLE;
                    auto result = gpio_config(&config);
                    if (result != ESP_OK) {
                        return result;
                    }
                }

                return ESP_OK;
            }

            void poll()
            {
                for (std::size_t index = 0; index < pins_.size(); ++index) {
                    const auto pin = pins_[index];
                    if (pin == GPIO_NUM_NC) {
                        continue;
                    }

                    const bool pressed = gpio_get_level(pin) == 0;
                    if (pressed && !pressed_[index]) {
                        // Replace this log with your button action.
                        ESP_LOGI("buttons", "Button %u pressed", static_cast<unsigned>(index + 1));
                    }
                    pressed_[index] = pressed;
                }
            }

        private:
            // Set one GPIO per button. Unassigned buttons are skipped.
            static constexpr std::array<gpio_num_t, \(count)> pins_ = {
                \(pins)
            };
            std::array<bool, pins_.size()> pressed_ = {};
        };
        """
    }

    private static func readme(options: ESPIDFProjectOptions) -> String {
        let touch = options.touchScreen ? "\n- Implement controller setup and contact reads in `main/touch_screen.hpp`." : ""
        let buttons = options.buttonCount > 0 ? "\n- Assign the \(options.buttonCount) GPIO entries in `main/buttons.hpp`. The example uses active-low buttons with pull-ups and logs presses. Add debounce and application actions for your hardware." : ""

        return """
        # ESP-IDF firmware

        Activate ESP-IDF 5.5 or later and run these commands from this folder.

        ```sh
        python -m pip install -r requirements.txt
        idf.py set-target esp32
        idf.py build
        idf.py -p PORT flash monitor
        ```

        Replace `esp32` with your chip and `PORT` with your board's serial port.
        The build runs `generate_lvgl.py` with the project YAML and compiles its
        output from the build directory. Edit the YAML in Embedded UI Designer.

        The starter initializes LVGL and loads the design with a headless display
        callback. Connect the hardware for your board before expecting visible
        output or input.

        - Initialize the panel and send the RGB565 pixel buffer in `main/display.hpp`.
          The starter uses the project's original dimensions. Update them here if
          required by your panel.\(touch)\(buttons)
        """
    }
}
