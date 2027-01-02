#pragma once
#import <Foundation/Foundation.h>

typedef void (^PassportBLEBytes)(NSData *data);
typedef void (^PassportBLEState)(BOOL connected);

@interface PassportBLE : NSObject
@property (nonatomic, copy) PassportBLEBytes onBytes;
@property (nonatomic, copy) PassportBLEState onState;
@property (nonatomic, readonly) BOOL connected;
- (void)start;
- (void)stop;
- (void)writeLine:(NSString *)line;
- (void)dropLink;
@end
