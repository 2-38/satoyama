import MetalKit
do {
    let renderer=try Renderer(MTLCreateSystemDefaultDevice()!)
    try report(renderer,CommandLine.arguments.last!)
} catch { print(error); exit(1) }
