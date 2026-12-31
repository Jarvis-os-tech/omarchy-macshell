CXX := g++
PKG_CFLAGS := $(shell pkg-config --cflags hyprland)
CXXFLAGS := -std=c++23 -shared -fPIC -O3 -Wall -Wextra -Wno-unused-parameter $(PKG_CFLAGS)
LDFLAGS := -lGLESv2

TARGET := wacos-genie.so

all: $(TARGET)

$(TARGET): main.cpp
	rm -f $(TARGET)
	$(CXX) $(CXXFLAGS) main.cpp -o $(TARGET) $(LDFLAGS)

clean:
	rm -f $(TARGET)

.PHONY: all clean
