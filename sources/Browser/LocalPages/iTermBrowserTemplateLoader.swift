//
//  iTermBrowserTemplateLoader.swift
//  iTerm2
//
//  Created by George Nachman on 6/18/25.
//

import Foundation

@available(macOS 11.0, *)
@objc(iTermBrowserTemplateLoader)
class iTermBrowserTemplateLoader: NSObject {
    static func load(template templateName: String, substitutions: [String: String] = [:]) -> String {
        let base = templateName.deletingPathExtension
        let ext = templateName.pathExtension
        return loadTemplate(named: base, type: ext, substitutions: substitutions)
    }

    static func loadTemplate(named templateName: String,
                             type: String,
                             substitutions: [String: String] = [:]) -> String {
        return substitute(expandedTemplate(named: templateName, type: type), substitutions: substitutions)
    }

    // Bundle files don't change while the app runs, so a template's shared
    // part (the common CSS and its includes) is expanded once per file. Only
    // the {{KEY}} substitutions, such as a session's secret, are made on every
    // call: re-expanding was most of the cost of each Sumi page's find and
    // copy-mode scripts (Phase 0, docs/plans/2026-12-16-sumi-electron.md §6).
    private static let expandedLock = NSLock()
    nonisolated(unsafe) private static var expanded: [String: String] = [:]

    private static func expandedTemplate(named templateName: String, type: String) -> String {
        let key = templateName + "." + type
        expandedLock.lock()
        let cached = expanded[key]
        expandedLock.unlock()
        if let cached {
            return cached
        }
        guard let path = Bundle.main.path(forResource: templateName, ofType: type),
              let template = try? String(contentsOfFile: path) else {
            it_fatalError(templateName)
        }
        let result = expandShared(template: template)
        expandedLock.lock()
        expanded[key] = result
        expandedLock.unlock()
        return result
    }

    private static func expandShared(template: String) -> String {
        var result = template
        
        // Replace {{COMMON_CSS}} with the actual CSS content
        if result.contains("{{COMMON_CSS}}") {
            let commonCSS = iTermBrowserCSSLoader.loadCommonCSS()
            result = result.replacingOccurrences(of: "{{COMMON_CSS}}", with: commonCSS)
        }
        
        // Handle {{INCLUDE:filename}} patterns. An included file may include
        // others (a Sumi chat page's shared head includes its styles), so this
        // repeats until none are left, a few levels deep at most.
        let includePattern = "\\{\\{INCLUDE:([^}]+)\\}\\}"
        let regex = try! NSRegularExpression(pattern: includePattern)
        for _ in 0..<4 {
            let range = NSRange(location: 0, length: result.utf16.count)

            // Find all include matches and replace them
            let matches = Array(regex.matches(in: result, range: range).reversed()) // Reverse to avoid index issues
            if matches.isEmpty {
                break
            }
            for match in matches {
                if let filenameRange = Range(match.range(at: 1), in: result) {
                    let filename = String(result[filenameRange])
                
                    // Extract name and extension from filename
                    let components = filename.split(separator: ".")
                    if components.count >= 2 {
                        let name = String(components.dropLast().joined(separator: "."))
                        let ext = String(components.last!)
                    
                        // Load the included file
                        if let includePath = Bundle.main.path(forResource: name, ofType: ext),
                           let includeContent = try? String(contentsOfFile: includePath) {
                            let fullRange = Range(match.range(at: 0), in: result)!
                            result.replaceSubrange(fullRange, with: includeContent)
                        } else {
                            it_fatalError("Could not load included file \(name).\(ext)")
                        }
                    }
                }
            }
        }

        return result
    }

    private static func substitute(_ template: String, substitutions: [String: String]) -> String {
        var result = template
        // Replace all other {{KEY}} substitutions
        for (key, value) in substitutions {
            let placeholder = "{{\(key)}}"
            result = result.replacingOccurrences(of: placeholder, with: value)
        }
        
        return result
    }
}
