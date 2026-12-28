CC ?= gcc
CFLAGS ?= -O2 -Wall -Wextra -Werror -std=c11 -D_POSIX_C_SOURCE=200809L
TARGET = dotz-theme

.PHONY: all clean install

all: $(TARGET)

$(TARGET): dotz-theme.c
	$(CC) $(CFLAGS) -o $@ $< -lm -lpng -ljpeg -lwebp

install: $(TARGET)
	install -Dm755 $(TARGET) "$(HOME)/.local/bin/$(TARGET)"

clean:
	rm -f $(TARGET)
