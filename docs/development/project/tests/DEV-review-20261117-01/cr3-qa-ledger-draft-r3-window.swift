import Cocoa
import CoreGraphics
import ApplicationServices
import Foundation

struct Problem: Error { let message: String; init(_ message: String) {self.message=message} }
let title = "cc-helper-ad016-r3-10_kehja"
let expectedWindow = 8501
func windows() -> [[String:Any]] { CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],kCGNullWindowID) as? [[String:Any]] ?? [] }
func bounds(_ w:[String:Any]) throws -> CGRect {guard let d=w[kCGWindowBounds as String] as? NSDictionary, let r=CGRect(dictionaryRepresentation:d) else {throw Problem("bounds unavailable")};return r}
func target() throws -> ([String:Any], NSRunningApplication, AXUIElement) {
 let matches=windows().filter { $0[kCGWindowNumber as String] as? NSNumber == NSNumber(value: expectedWindow) && $0[kCGWindowName as String] as? String == title && $0[kCGWindowOwnerName as String] as? String == "微信开发者工具" }
 guard matches.count==1, let pid=(matches[0][kCGWindowOwnerPID as String] as? NSNumber)?.int32Value, let app=NSRunningApplication(processIdentifier:pid) else {throw Problem("isolated window missing or ambiguous")}
 var refs:CFTypeRef?; guard AXUIElementCopyAttributeValue(AXUIElementCreateApplication(pid),kAXWindowsAttribute as CFString,&refs) == .success, let list=refs as? [AXUIElement] else {throw Problem("cannot read target AX windows")}; let ax=list.filter { ref in var n:CFTypeRef?;return AXUIElementCopyAttributeValue(ref,kAXTitleAttribute as CFString,&n) == .success && n as? String == title }; guard ax.count==1 else {throw Problem("cannot match target AX title")};return(matches[0],app,ax[0])
}
func run() throws {let (w,app,ax)=try target();let mode=CommandLine.arguments.dropFirst().first ?? "status";let rect=try bounds(w)
 switch mode {
 case "raise":
  _ = app.activate(options: [.activateAllWindows]); guard AXUIElementPerformAction(ax,kAXRaiseAction as CFString) == .success else {throw Problem("raise rejected")}
  Thread.sleep(forTimeInterval:0.4)
 case "place","restore":
  var position=mode == "place" ? CGPoint(x:50,y:58) : CGPoint(x:1280,y:725)
  guard let val=AXValueCreate(.cgPoint,&position),AXUIElementSetAttributeValue(ax,kAXPositionAttribute as CFString,val) == .success else {throw Problem("move rejected")}
  Thread.sleep(forTimeInterval:0.35)
 case "click":
  guard CommandLine.arguments.count==4,let x=Double(CommandLine.arguments[2]),let y=Double(CommandLine.arguments[3]),x>0,y>0,x<rect.width,y<rect.height,NSWorkspace.shared.frontmostApplication?.processIdentifier==app.processIdentifier else {throw Problem("require foreground isolated window and verified logical coordinates")}
  let p=CGPoint(x:rect.minX+x,y:rect.minY+y); var element:AXUIElement?;guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(),Float(p.x),Float(p.y),&element) == .success,let hovered=element else{throw Problem("cannot verify target under pointer")};var owner:pid_t=0; guard AXUIElementGetPid(hovered,&owner) == .success,owner==app.processIdentifier else{throw Problem("accessibility hit belongs to another process")};let hit=windows().first { (try? bounds($0).contains(p))==true && ($0[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value==owner };guard hit?[kCGWindowNumber as String] as? NSNumber==w[kCGWindowNumber as String] as? NSNumber,CGDisplayBounds(CGMainDisplayID()).contains(p) else {throw Problem("point not visibly owned by isolated window")}
  for type in [CGEventType.mouseMoved,.leftMouseDown,.leftMouseUp] {guard let ev=CGEvent(mouseEventSource:nil,mouseType:type,mouseCursorPosition:p,mouseButton:.left) else {throw Problem("cannot create mouse event")};ev.post(tap:.cghidEventTap);Thread.sleep(forTimeInterval:0.06)}
 case "status": break
 default:throw Problem("unknown action")}
 print("\(mode) isolated=\(title), id=\(w[kCGWindowNumber as String] ?? 0), priorBounds=\(rect), frontmost=\(app.isActive)")
}
do {try run()} catch {fputs("\(error)\n",stderr);exit(1)}
