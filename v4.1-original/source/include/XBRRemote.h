#ifndef XBR_REMOTE_H
#define XBR_REMOTE_H

#import <CoreFoundation/CoreFoundation.h>
#include <stdint.h>

enum {
    XBRBtnA = 1 << 0,
    XBRBtnB = 1 << 1,
    XBRBtnX = 1 << 2,
    XBRBtnY = 1 << 3,
    XBRBtnLB = 1 << 4,
    XBRBtnRB = 1 << 5,
    XBRBtnView = 1 << 6,
    XBRBtnMenu = 1 << 7,
    XBRBtnLS = 1 << 8,
    XBRBtnRS = 1 << 9,
};

enum {
    XBRDirNeutral = 0,
    XBRDirUp = 1,
    XBRDirUpRight = 2,
    XBRDirRight = 3,
    XBRDirDownRight = 4,
    XBRDirDown = 5,
    XBRDirDownLeft = 6,
    XBRDirLeft = 7,
    XBRDirUpLeft = 8,
};

typedef struct {
    uint32_t buttons;
    uint8_t dpad;
    int16_t leftX;
    int16_t leftY;
    uint8_t raw14;   // report byte14 原始值（调试用）
    uint8_t raw15;   // report byte15 原始值（调试用）
} XBRInputState;

#endif
