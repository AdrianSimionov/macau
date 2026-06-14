CC = clang
ARCH ?= $(shell uname -m)
VERSION ?= dev
CFLAGS = -framework CoreGraphics -framework Foundation -framework AppKit -framework ScreenCaptureKit -framework ApplicationServices -fobjc-arc -I. -Icommands -mmacosx-version-min=15.2 -arch $(ARCH) -DMACAU_VERSION=\"$(VERSION)\"
TARGET = macau
SOURCES = main.m parser.m variables.m commands.m evaluator.m lexer.m commands/CommandRegistry.m commands/cmd_mousegetpos.m commands/cmd_sleep.m commands/cmd_consolewrite.m commands/cmd_mousemove.m commands/cmd_mouseclick.m commands/cmd_send.m commands/cmd_mousedown.m commands/cmd_mouseup.m commands/cmd_mouseclickdrag.m commands/cmd_mousegetcursor.m commands/cmd_mousewheel.m commands/pixel_utils.m commands/cmd_pixelgetcolor.m commands/cmd_pixelsearch.m commands/cmd_pixelchecksum.m commands/cmd_string_funcs.m commands/cmd_math_funcs.m commands/cmd_type_funcs.m commands/cmd_process_funcs.m commands/cmd_file_funcs.m commands/cmd_clipboard_funcs.m commands/cmd_window_funcs.m commands/cmd_callback_funcs.m commands/cmd_misc_funcs.m commands/cmd_binary_funcs.m commands/cmd_extra_funcs.m

all: $(TARGET)

$(TARGET): $(SOURCES)
	$(CC) $(CFLAGS) -o $@ $^

release:
	ARCH=arm64 $(MAKE) $(TARGET) VERSION=$(VERSION)
	mv $(TARGET) $(TARGET)-arm64
	ARCH=x86_64 $(MAKE) $(TARGET) VERSION=$(VERSION)
	mv $(TARGET) $(TARGET)-x86_64

clean:
	rm -f $(TARGET) $(TARGET)-arm64 $(TARGET)-x86_64

.PHONY: all clean release
