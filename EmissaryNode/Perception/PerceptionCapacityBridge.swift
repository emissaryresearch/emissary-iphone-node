import Foundation

/// D4: "While a perception session runs, the phone tells the Supervisor it has reduced research
/// capacity (heartbeat field research_capacity: 'reduced')." A tiny, single-purpose bridge so
/// Worker.swift's existing heartbeat() needs only ONE added line (see the edit there) rather
/// than importing the whole Perception/Core V4 module - "don't rewrite the research node" (D3).
enum PerceptionCapacityBridge {
    static var isReduced: Bool = false
}
