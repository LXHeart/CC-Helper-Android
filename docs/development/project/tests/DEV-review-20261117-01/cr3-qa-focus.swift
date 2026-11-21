import Cocoa
import ApplicationServices
func attr(_ e:AXUIElement,_ key:String)->CFTypeRef?{var v:CFTypeRef?; return AXUIElementCopyAttributeValue(e,key as CFString,&v) == .success ? v:nil}
guard let app=NSWorkspace.shared.frontmostApplication,app.bundleURL?.path=="/Applications/wechatwebdevtools.app" else {print("frontmost mismatch");exit(1)}
let a=AXUIElementCreateApplication(app.processIdentifier)
guard let win=attr(a,"AXFocusedWindow"),let obj=attr(a,"AXFocusedUIElement"), (attr(win as! AXUIElement,"AXTitle") as? String)=="cc-helper-cr1-ide-auvh0ncf" else {print("isolated focus unavailable");exit(1)}
let node=obj as! AXUIElement
for k in ["AXRole","AXTitle","AXDescription","AXIdentifier","AXFocused"]{print(k,attr(node,k) ?? "(unavailable)" as CFString)}
