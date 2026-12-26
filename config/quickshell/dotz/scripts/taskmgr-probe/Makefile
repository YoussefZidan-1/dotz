CC ?= gcc
CFLAGS ?= -O2 -Wall -Wextra -std=c11 -D_POSIX_C_SOURCE=200809L
TARGET = taskmgr-probe

.PHONY: all clean

all: $(TARGET)

$(TARGET): taskmgr-probe.c
	$(CC) $(CFLAGS) -o $@ $<

clean:
	rm -f $(TARGET)
