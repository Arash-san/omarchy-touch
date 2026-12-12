CC ?= cc
CFLAGS ?= -O2 -Wall -Wextra
SCANNER ?= wayland-scanner
XML = input-method-unstable-v2.xml
BIN = omarchy-tablet-imd

.PHONY: all clean
all: $(BIN)

input-method-v2-client-protocol.h: $(XML)
	$(SCANNER) client-header $< $@

input-method-v2-protocol.c: $(XML)
	$(SCANNER) private-code $< $@

$(BIN): omarchy-tablet-imd.c input-method-v2-protocol.c input-method-v2-client-protocol.h
	$(CC) $(CPPFLAGS) $(CFLAGS) $(shell pkg-config --cflags wayland-client) $(filter %.c,$^) $(LDFLAGS) -o $@ $(shell pkg-config --libs wayland-client)

clean:
	rm -f $(BIN) input-method-v2-client-protocol.h input-method-v2-protocol.c
