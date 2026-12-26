import Foundation
import IOKit
import IOUSBHost

/// The keypad's configuration interface. macOS attaches no driver to it, so it
/// opens without any permission; the keys themselves are never read.
final class KeypadUSB {
  enum Failure: LocalizedError {
    case notConnected, unexpectedDevice, timedOut, usb(Error), status(IOReturn)

    var errorDescription: String? {
      switch self {
      case .notConnected: return "키패드가 USB로 연결돼 있지 않습니다."
      case .unexpectedDevice: return "이 키패드의 설정 방식이 예상과 달라 쓰지 않았습니다."
      case .timedOut: return "키패드가 응답하지 않습니다. USB를 뽑았다 다시 꽂아 보세요."
      case .usb(let error): return "USB 통로를 열지 못했습니다: \(error.localizedDescription)"
      case .status(let code): return "키패드에 쓰지 못했습니다 (코드 \(String(UInt32(bitPattern: code), radix: 16)))."
      }
    }
  }

  private static let vendor = 0x1189, product = 0x8890, interfaceNumber = 1

  private let interface: IOUSBHostInterface
  private let pipe: IOUSBHostPipe

  static var isConnected: Bool {
    guard let service = findInterface() else { return false }
    IOObjectRelease(service)
    return true
  }

  /// Opens the interface and checks its report format; writes nothing.
  init() throws {
    guard let service = Self.findInterface() else { throw Failure.notConnected }
    defer { IOObjectRelease(service) }
    let interface: IOUSBHostInterface
    do {
      interface = try IOUSBHostInterface(__ioService: service, options: [], queue: nil, interestHandler: nil)
    } catch { throw Failure.usb(error) }
    do {
      let (endpoint, length) = try Self.output(of: interface)
      guard Self.takesOurReports(try Self.reportDescriptor(of: interface, length: length)) else { throw Failure.unexpectedDevice }
      pipe = try interface.copyPipe(withAddress: endpoint)
      self.interface = interface
    } catch {
      interface.destroy()
      throw error is Failure ? error : Failure.usb(error)
    }
  }

  func close() { interface.destroy() }

  /// Blocks until the keypad took the report; call it off the main thread.
  func write(_ report: [UInt8]) throws {
    let finished = DispatchSemaphore(value: 0)
    var status: IOReturn = kIOReturnTimeout
    do {
      try pipe.enqueueIORequest(with: NSMutableData(data: Data(report)), completionTimeout: 0) { result, _ in
        status = result
        finished.signal()
      }
    } catch { throw Failure.usb(error) }
    if finished.wait(timeout: .now() + 1) == .timedOut {
      try? pipe.__abort(with: .synchronous)
      throw Failure.timedOut
    }
    guard status == kIOReturnSuccess else { throw Failure.status(status) }
  }

  // MARK: Finding and checking

  private static func findInterface() -> io_service_t? {
    var iterator: io_iterator_t = 0
    guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOUSBHostInterface"), &iterator) == KERN_SUCCESS
    else { return nil }
    defer { IOObjectRelease(iterator) }
    while case let service = IOIteratorNext(iterator), service != 0 {
      if number(service, "idVendor") == vendor, number(service, "idProduct") == product,
        number(service, "bInterfaceNumber") == interfaceNumber
      { return service }
      IOObjectRelease(service)
    }
    return nil
  }

  private static func number(_ service: io_service_t, _ key: String) -> Int? {
    let options = IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)
    return (IORegistryEntrySearchCFProperty(service, kIOServicePlane, key as CFString, nil, options) as? NSNumber)?.intValue
  }

  /// The OUT endpoint and the report descriptor's length, from the configuration descriptor.
  private static func output(of interface: IOUSBHostInterface) throws -> (endpoint: Int, length: Int) {
    let descriptor = interface.configurationDescriptor
    let total = Int(UInt16(littleEndian: descriptor.pointee.wTotalLength))
    let bytes = [UInt8](UnsafeRawBufferPointer(start: descriptor, count: total))
    var index = 0, current = -1, endpoint: Int?, length: Int?
    while index + 1 < bytes.count, bytes[index] > 1, index + Int(bytes[index]) <= bytes.count {
      let entry = Array(bytes[index..<index + Int(bytes[index])])
      switch entry[1] {
      case 0x04 where entry.count > 2: current = Int(entry[2])
      case 0x21 where current == interfaceNumber && entry.count > 8: length = Int(entry[7]) | Int(entry[8]) << 8
      case 0x05 where current == interfaceNumber && entry.count > 2 && entry[2] & 0x80 == 0: endpoint = Int(entry[2])
      default: break
      }
      index += entry.count
    }
    guard let endpoint, let length, length > 0 else { throw Failure.unexpectedDevice }
    return (endpoint, length)
  }

  private static func reportDescriptor(of interface: IOUSBHostInterface, length: Int) throws -> [UInt8] {
    var request = IOUSBDeviceRequest()
    request.bmRequestType = 0x81
    request.bRequest = 6
    request.wValue = 0x2200
    request.wIndex = UInt16(interfaceNumber)
    request.wLength = UInt16(length)
    let data = NSMutableData(data: Data(count: length))
    var received = 0
    try interface.__send(request, data: data, bytesTransferred: &received, completionTimeout: 1)
    return [UInt8]((data as Data).prefix(received))
  }

  /// A vendor-defined page (06 xx FF) whose report has our ID (85 03): another
  /// firmware under the same USB ID must not be written to.
  static func takesOurReports(_ descriptor: [UInt8]) -> Bool {
    guard descriptor.count > 3, descriptor[0] == 0x06, descriptor[2] == 0xFF else { return false }
    return zip(descriptor, descriptor.dropFirst()).contains { $0 == (0x85, KeypadPackets.reportID) }
  }
}
