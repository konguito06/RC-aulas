# Download application (Lab 2, Part 1)
#   make                      build bin/download
#   make run URL=ftp://...    build and download URL into the current directory
#   make clean

CC = gcc
CFLAGS = -Wall -Wextra -O2

SRC = src
BIN = bin

URL ?= ftp://ftp.netlab.fe.up.pt/pub/README

.PHONY: all
all: $(BIN)/download

$(BIN)/download: $(wildcard $(SRC)/*.c) $(wildcard $(SRC)/*.h) | $(BIN)
	$(CC) $(CFLAGS) -o $@ $(wildcard $(SRC)/*.c)

$(BIN):
	mkdir -p $(BIN)

.PHONY: run
run: all
	./$(BIN)/download $(URL)

.PHONY: clean
clean:
	rm -rf $(BIN)
