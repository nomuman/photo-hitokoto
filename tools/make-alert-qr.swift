import CoreImage
import CoreImage.CIFilterBuiltins
import ImageIO
import Vision

let value = FileHandle.standardInput.readDataToEndOfFile()
let filter = CIFilter.qrCodeGenerator()
filter.message = value
filter.correctionLevel = "Q"
guard let code = filter.outputImage else { exit(1) }
let margin = code.extent.insetBy(dx: -6, dy: -6)
let background = CIImage(color: .white).cropped(to: margin)
let image = code.composited(over: background).transformed(by: .init(scaleX: 12, y: 12))
let context = CIContext(options: [.useSoftwareRenderer: true])
guard let result = context.createCGImage(image, from: image.extent) else { exit(1) }
let read = VNDetectBarcodesRequest()
read.symbologies = [.qr]
try VNImageRequestHandler(cgImage: result).perform([read])
guard read.results?.first?.payloadStringValue == String(data: value, encoding: .utf8) else { exit(1) }
let data = NSMutableData()
guard let output = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil) else { exit(1) }
CGImageDestinationAddImage(output, result, nil)
guard CGImageDestinationFinalize(output) else { exit(1) }
FileHandle.standardOutput.write(data as Data)
