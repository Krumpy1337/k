AS        := as
AR        := ar
CC        := gcc
MINGW_CC  := x86_64-w64-mingw32-gcc

BUILD_DIR := build
LIBK_RT   := $(BUILD_DIR)/libk_rt.a
K_RT_OBJ  := $(BUILD_DIR)/k_rt.o
K_RT_WIN  := $(BUILD_DIR)/k_rt_win.o

WIN_CFLAGS := -ffreestanding -fno-builtin -nostdlib \
              -mno-stack-arg-probe -Wframe-larger-than=2048 \
              -Werror -O2 -Wall -Wextra

.PHONY: all test clean

all: $(LIBK_RT) $(K_RT_WIN)

$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

$(K_RT_OBJ): linux/k_rt.S Makefile | $(BUILD_DIR)
	$(AS) --64 -o $@ $<

$(LIBK_RT): $(K_RT_OBJ)
	rm -f $@
	$(AR) rcD $@ $<

$(K_RT_WIN): windows/k_rt.c Makefile | $(BUILD_DIR)
	$(MINGW_CC) $(WIN_CFLAGS) -c -o $@ $<

test:
	$(MAKE) -B all
	bash ./test/run_tests.sh

clean:
	rm -rf $(BUILD_DIR)
