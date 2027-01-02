#import "passport_ble.h"
#import <CoreBluetooth/CoreBluetooth.h>

static NSString *const kName = @"SayKeyPad";
static CBUUID *svcUUID(void) {
    return [CBUUID UUIDWithString:@"6E400001-B5A3-F393-E0A9-E50E24DCCA9E"];
}
static CBUUID *rxUUID(void) {
    return [CBUUID UUIDWithString:@"6E400002-B5A3-F393-E0A9-E50E24DCCA9E"];
}
static CBUUID *txUUID(void) {
    return [CBUUID UUIDWithString:@"6E400003-B5A3-F393-E0A9-E50E24DCCA9E"];
}

@interface PassportBLE () <CBCentralManagerDelegate, CBPeripheralDelegate>
@property (nonatomic, strong) CBCentralManager *central;
@property (nonatomic, strong) CBPeripheral *peripheral;
@property (nonatomic, strong) CBCharacteristic *rx;
@property (nonatomic, strong) CBCharacteristic *tx;
@property (nonatomic, assign) BOOL connected;
@property (nonatomic, assign) BOOL wantRun;
@end

@implementation PassportBLE
- (void)start {
    self.wantRun = YES;
    if (!self.central)
        self.central = [[CBCentralManager alloc] initWithDelegate:self queue:dispatch_get_main_queue()];
    else
        [self scan];
}
- (void)stop {
    self.wantRun = NO;
    [self.central stopScan];
    if (self.peripheral)
        [self.central cancelPeripheralConnection:self.peripheral];
    [self resetLink];
}
- (void)dropLink {
    if (self.peripheral)
        [self.central cancelPeripheralConnection:self.peripheral];
    [self resetLink];
    if (self.wantRun)
        [self scan];
}
- (void)writeLine:(NSString *)line {
    if (!self.connected || !self.rx || !line.length)
        return;
    NSData *data = [[line stringByAppendingString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding];
    CBCharacteristicWriteType type = (self.rx.properties & CBCharacteristicPropertyWriteWithoutResponse)
                                         ? CBCharacteristicWriteWithoutResponse
                                         : CBCharacteristicWriteWithResponse;
    [self.peripheral writeValue:data forCharacteristic:self.rx type:type];
}
- (void)resetLink {
    self.connected = NO;
    self.rx = nil;
    self.tx = nil;
    self.peripheral = nil;
    if (self.onState)
        self.onState(NO);
}
- (void)scan {
    if (!self.wantRun || self.central.state != CBManagerStatePoweredOn || self.peripheral)
        return;
    [self.central scanForPeripheralsWithServices:nil
                                         options:@{CBCentralManagerScanOptionAllowDuplicatesKey : @NO}];
}
- (void)centralManagerDidUpdateState:(CBCentralManager *)central {
    if (central.state == CBManagerStatePoweredOn)
        [self scan];
    else
        [self resetLink];
}
- (void)centralManager:(CBCentralManager *)central
 didDiscoverPeripheral:(CBPeripheral *)peripheral
     advertisementData:(NSDictionary<NSString *, id> *)advertisementData
                  RSSI:(NSNumber *)RSSI {
    (void)central;
    (void)RSSI;
    NSString *name = peripheral.name ?: advertisementData[CBAdvertisementDataLocalNameKey];
    NSString *local = advertisementData[CBAdvertisementDataLocalNameKey];
    NSArray *uuids = advertisementData[CBAdvertisementDataServiceUUIDsKey];
    NSCharacterSet *hex = [NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"];
    BOOL macName = name.length == 12 && [name rangeOfCharacterFromSet:hex.invertedSet].location == NSNotFound;
    BOOL match = [name isEqualToString:kName] || [local isEqualToString:kName] || macName ||
                 [uuids containsObject:svcUUID()];
    if (!match || self.peripheral)
        return;
    self.peripheral = peripheral;
    peripheral.delegate = self;
    [self.central stopScan];
    [self.central connectPeripheral:peripheral options:nil];
}
- (void)centralManager:(CBCentralManager *)central didConnectPeripheral:(CBPeripheral *)peripheral {
    (void)central;
    [peripheral discoverServices:@[ svcUUID() ]];
}
- (void)centralManager:(CBCentralManager *)central
 didFailToConnectPeripheral:(CBPeripheral *)peripheral
                     error:(NSError *)error {
    (void)central;
    (void)peripheral;
    (void)error;
    [self resetLink];
    [self scan];
}
- (void)centralManager:(CBCentralManager *)central
 didDisconnectPeripheral:(CBPeripheral *)peripheral
                  error:(NSError *)error {
    (void)central;
    (void)peripheral;
    (void)error;
    [self resetLink];
    [self scan];
}
- (void)peripheral:(CBPeripheral *)peripheral didDiscoverServices:(NSError *)error {
    if (error) {
        [self.central cancelPeripheralConnection:peripheral];
        return;
    }
    for (CBService *service in peripheral.services)
        [peripheral discoverCharacteristics:@[ rxUUID(), txUUID() ] forService:service];
}
- (void)peripheral:(CBPeripheral *)peripheral
 didDiscoverCharacteristicsForService:(CBService *)service
             error:(NSError *)error {
    if (error)
        return;
    for (CBCharacteristic *c in service.characteristics) {
        if ([c.UUID isEqual:rxUUID()])
            self.rx = c;
        if ([c.UUID isEqual:txUUID()]) {
            self.tx = c;
            [peripheral setNotifyValue:YES forCharacteristic:c];
        }
    }
}
- (void)peripheral:(CBPeripheral *)peripheral
 didUpdateNotificationStateForCharacteristic:(CBCharacteristic *)characteristic
             error:(NSError *)error {
    (void)peripheral;
    if (error || !characteristic.isNotifying)
        return;
    self.connected = YES;
    if (self.onState)
        self.onState(YES);
    [self writeLine:@"SK PING"];
}
- (void)peripheral:(CBPeripheral *)peripheral
 didUpdateValueForCharacteristic:(CBCharacteristic *)characteristic
             error:(NSError *)error {
    (void)peripheral;
    if (error || !characteristic.value.length)
        return;
    if (self.onBytes)
        self.onBytes(characteristic.value);
}
@end
