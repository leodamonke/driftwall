// Renders the bundled scenes. usage: render <scene 0-25, or scene:mood 0-3> <out.mov|out.png> [width height fps seconds | phase]
import Foundation
import Metal

let a = CommandLine.arguments
let still = a[2].hasSuffix(".png")
let W = a.count > 3 ? Int(a[3])! : 3200, H = a.count > 4 ? Int(a[4])! : 1800
let fps = still ? 1 : (a.count > 5 ? Int(a[5])! : 60), secs = still ? 1 : (a.count > 6 ? Int(a[6])! : 20)
let phase0 = still && a.count > 5 ? Float(a[5])! : 0

let which = a[1].split(separator: ":").map { Int32($0)! }
struct U { var res: SIMD2<Float>; var ph: Float; var scene: Int32; var mood: Int32; var pass: Int32 = 0 }
let dev = MTLCreateSystemDefaultDevice()!, q = dev.makeCommandQueue()!
// EXTRA names a second shader file with its own `render2`, for sets kept out of the public app
let extra = ProcessInfo.processInfo.environment["EXTRA"]
let src = try String(contentsOf: URL(fileURLWithPath: a[0]).deletingLastPathComponent().appendingPathComponent("scenes.metal"), encoding: .utf8) + (extra.map { try String(contentsOfFile: $0, encoding: .utf8) } ?? "")
let pipe = try dev.makeComputePipelineState(function: dev.makeLibrary(source: src, options: nil).makeFunction(name: extra == nil ? "render" : "render2")!)
let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Unorm, width: W, height: H, mipmapped: false)
td.usage = [.shaderWrite, .shaderRead]
let tex = dev.makeTexture(descriptor: td)!, first = dev.makeTexture(descriptor: td)!
// 3D scenes: pass 1 takes one sample per pixel, pass 2 adds three more only where neighbours differ
let slow = extra != nil || which[0] == 23
let row = W * 8, buf = dev.makeBuffer(length: row * H, options: .storageModeShared)!

let ff = Process(), input = Pipe()
ff.executableURL = URL(fileURLWithPath: "/opt/homebrew/bin/ffmpeg")
ff.arguments = ["-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgba64le", "-s", "\(W)x\(H)", "-r", "\(fps)", "-i", "-"]
    + (still ? ["-frames:v", "1"] : ["-vf", "scale=out_color_matrix=bt709:out_range=tv,format=p010le", "-c:v", "hevc_videotoolbox", "-profile:v", "main10",
        "-b:v", "8M", "-maxrate", "14M", "-g", "\(fps)", "-tag:v", "hvc1", "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-movflags", "+faststart"]) + [a[2]]
ff.standardInput = input
try ff.run()
for i in 0..<(fps * secs) {
    try autoreleasepool {
        var u = U(res: .init(Float(W), Float(H)), ph: still ? phase0 : Float(i) / Float(fps * secs), scene: which[0], mood: which.count > 1 ? which[1] : 0)
        let cb = q.makeCommandBuffer()!, e = cb.makeComputeCommandEncoder()!
        e.setComputePipelineState(pipe)
        for pass in slow ? [1, 2] : [0] {
            u.pass = Int32(pass)
            e.setTexture(pass == 1 ? first : tex, index: 0); e.setTexture(pass == 1 ? tex : first, index: 1); e.setBytes(&u, length: MemoryLayout<U>.stride, index: 0)
            e.dispatchThreads(.init(width: W, height: H, depth: 1), threadsPerThreadgroup: .init(width: 16, height: 16, depth: 1))
        }
        e.endEncoding()
        let b = cb.makeBlitCommandEncoder()!
        b.copy(from: tex, sourceSlice: 0, sourceLevel: 0, sourceOrigin: .init(), sourceSize: .init(width: W, height: H, depth: 1),
               to: buf, destinationOffset: 0, destinationBytesPerRow: row, destinationBytesPerImage: row * H); b.endEncoding()
        cb.commit(); cb.waitUntilCompleted()
        if let err = cb.error { fatalError("\(err)") }
        try input.fileHandleForWriting.write(contentsOf: Data(bytesNoCopy: buf.contents(), count: row * H, deallocator: .none))
    }
}
try input.fileHandleForWriting.close()
ff.waitUntilExit()
exit(ff.terminationStatus)
