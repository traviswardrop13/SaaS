#!/usr/bin/env python3
"""Compile the shipped journey models and drive both powered and unpowered turns.
Pass a project directory to run against the prior Swift build for comparison.
"""
from pathlib import Path
import subprocess
import sys
import tempfile

root = Path(sys.argv[1] if len(sys.argv) > 1 else Path(__file__).resolve().parents[1]).resolve()
src = root / 'SonaNativePreview/Sources'
rules = root / 'modules/SonaFamilyRules/Sources/SonaFamilyRules'
motion = (rules / 'NativeTreasureMotion.swift').read_text()
motion = motion[:motion.index('guard let url = Bundle.module.url')] + r'''
            let url = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("\(name).js")
            guard ''' + motion[motion.index('let text = try?'):]
race = (src / 'NativeRaceCourse.swift').read_text()
space = (src / 'NativeSpaceFlight.swift').read_text()
map_board = (src / 'NativeTreasureBoard.swift').read_text()
magnet = ''
if 'enum NativeTreasureMagnet' in map_board:
    magnet = '@MainActor ' + map_board[map_board.index('enum NativeTreasureMagnet'):].split('\n}')[0] + '\n}'
checks = r'''
@main enum JourneyChecks {
    @MainActor static func main() throws {
        var failures: [String] = []
        var checks = 0
        func check(_ ok: Bool, _ note: String) {
            checks += 1
            if !ok { failures.append(note) }
        }

        func drive(_ powered: Bool, _ offset: Double, brake: Bool = false) -> NativeRaceCourse {
            var run = NativeRaceCourse()
            run.startLeg(0, little: false, voicePower: powered)
            run.steer(to: offset)
            for _ in 0..<180 {
                _ = run.tick(seconds:1/45, width:390, active:true, steering:true, braking:brake)
            }
            return run
        }
        let ordinary = drive(false, 0.42)
        var turbo = drive(true, 0.42)
        check(turbo.distance > ordinary.distance * 1.6 && turbo.distance < 94, "Turbo opens faster but leaves time to steer")
        check(abs(turbo.car - 0.42) < 0.001 && turbo.stars == 1, "Turbo attracts the near star")
        check(abs(drive(true, -0.65).distance - turbo.distance) < 0.001, "Turbo protects from first cone")
        check(drive(true, 0.42, brake:true).distance < turbo.distance * 0.5, "Brake works in turbo")
        let stopped = turbo.distance
        _ = turbo.tick(seconds:10, width:390, active:false, steering:true, braking:false)
        check(stopped == turbo.distance, "Pause freezes the turbo road")
        turbo.grantHelp()
        _ = turbo.tick(seconds:0.04, width:390, active:true, steering:false, braking:false)
        check(turbo.distance - stopped < 0.4, "Pit crew slows a boosted car")
        for _ in 0..<120 { _ = turbo.tick(seconds:0.04, width:390, active:true, steering:true, braking:false) }
        turbo.freezeInput()
        turbo.grantHelp()
        let afterHelp = turbo.distance
        _ = turbo.tick(seconds:0.04, width:390, active:true, steering:false, braking:false)
        check(afterHelp > 96 && turbo.distance - afterHelp < 0.4, "Resuming and asking again never refill the trail")
        var idle = NativeRaceCourse()
        idle.startLeg(2, little:false, voicePower:true)
        for _ in 0..<850 { _ = idle.tick(seconds:0.04, width:390, active:true, steering:false, braking:false) }
        check(idle.driving && idle.atRing, "An untouched car waits even in the center lane")

        for width in [255.0, 354, 564] {
            var run = NativeRaceCourse()
            for leg in 0..<8 {
                run.startLeg(leg, little:leg.isMultiple(of:2), voicePower:true)
                run.steer(to:run.ringX)
                var arrivals = 0, dones = 0
                for _ in 0..<850 {
                    let event = run.tick(seconds:1/45, width:width, active:true, steering:false, braking:false)
                    if event == .arrived { arrivals += 1 }
                    if event == .done { dones += 1 }
                }
                check(arrivals == 1 && dones == 1, "Race once per leg \(leg) at \(width)")
            }
            let trip = NativeSpaceFlight.Trip(worlds:NativeSpaceFlight.worlds, pads:Array(repeating:0.5, count:8))
            func drop(_ powered: Bool, aim: Bool) -> NativeSpaceFlight {
                var ship = NativeSpaceFlight(stage:0, little:false, trip:trip)
                ship.resize(width:width, height:width * 1.36)
                ship.start()
                _ = ship.step(seconds:8, steering:-1, thrust:false, active:false, starCushion:powered)
                check(ship.x == 0.77 && ship.vy == 0, "Paused ship stays put")
                for _ in 0..<450 {
                    let steer = (ship.padX - ship.x) * 12 - ship.vx * 9
                    let event = ship.step(seconds:0.02, steering:aim ? steer : 0, thrust:false, active:true, starCushion:powered)
                    if event != .none { break }
                }
                return ship
            }
            check(drop(false, aim:true).misses == 1, "Unpowered hard drop retries")
            check(drop(true, aim:false).misses == 1, "Cushion cannot steer or catch a missed pad")
            var landed = drop(true, aim:true)
            check(landed.phase == .celebrating, "Pad slows a fast centered drop")
            var done = 0
            for _ in 0..<150 {
                if landed.step(seconds:0.04, steering:0, thrust:false, active:true, starCushion:true) == .done { done += 1 }
            }
            check(done == 1, "Touchdown reports once")
            let variedTrip = NativeSpaceFlight.Trip(worlds:NativeSpaceFlight.worlds, pads:[0.5,0.72,0.24,0.57,0.3,0.77,0.35,0.58])
            for leg in 0..<8 {
                var ship = NativeSpaceFlight(stage:leg, little:leg.isMultiple(of:2), trip:variedTrip)
                ship.resize(width:width, height:width * 1.38)
                var touchdowns = 0, reports = 0
                for _ in 0..<1100 {
                    if ship.phase == .ready {
                        if ship.misses == 1 { ship.easyFlight() }
                        ship.start()
                    }
                    let steer = ship.ladder >= 3 ? 0 : (ship.padX - ship.x) * 12 - ship.vx * 9
                    let event = ship.step(seconds:0.04, steering:steer, thrust:false, active:true, starCushion:true)
                    if event == .touchdown { touchdowns += 1 }
                    if event == .done { reports += 1 }
                }
                check(touchdowns == 1 && reports == 1, "Space once per leg \(leg) at \(width)")
            }
        }

        func sail(_ powered: Bool, gap: Double) throws -> NativeTreasureMotion.Snapshot {
            let sea = try NativeTreasureMotion(seed:7)
            var s = try sea.beginLeg(0)
            let start = s.boat, goal = s.goal
            let length = hypot(start.x-goal.x, (start.y-goal.y)*1.5)
            let near = NativeTreasureMotion.Point(x:goal.x+(start.x-goal.x)*gap/length, y:goal.y+(start.y-goal.y)*gap/length)
            try sea.pointerDown(start)
            try sea.pointerMove(near)
            s = try NativeTreasureMagnet.release(near, on:sea, powered:powered)
            check(s.calm == 0 && s.arrivals == 0 && s.moving, "Drawing only sets a course")
            for _ in 0..<180 {
                s = try sea.step(seconds:0.04)
                if s.completions > 0 || s.misses > 0 { break }
            }
            return s
        }
        let near = try sail(true, gap:0.076)
        check(near.misses == 0 && near.arrivals == 1 && near.completions == 1, "Gold ring draws a close route into port")
        check(try sail(false, gap:0.076).misses == 1, "An unpowered short route misses")
        check(try sail(true, gap:0.18).misses == 1, "A far route still misses")
        let sea = try NativeTreasureMotion(seed:7)
        let harbor = try sea.beginLeg(0)
        try sea.pointerDown(harbor.boat)
        let tap = try NativeTreasureMagnet.release(harbor.goal, on:sea, powered:true)
        check(!tap.moving && tap.route.isEmpty, "No draft cannot sail")
        try sea.pointerDown(harbor.boat)
        try sea.pointerMove(harbor.goal)
        try sea.pause()
        let canceled = try NativeTreasureMagnet.release(harbor.goal, on:sea, powered:true)
        check(!canceled.moving && canceled.route.isEmpty, "Interrupted route cannot snap")
        let voyage = try NativeTreasureMotion(seed:49866, unit:260)
        for leg in 0..<8 {
            var state = try voyage.beginLeg(leg)
            for attempt in 0..<3 {
                if attempt > 0 || leg.isMultiple(of:2) { state = try voyage.grantHelp() }
                try voyage.pointerDown(state.boat)
                for point in state.channel { try voyage.pointerMove(point) }
                state = try NativeTreasureMagnet.release(state.goal, on:voyage, powered:true)
                for _ in 0..<600 {
                    state = try voyage.step(seconds:0.04)
                    if state.completions == leg + 1 || state.misses > attempt { break }
                }
                if state.completions == leg + 1 { break }
            }
            check(state.arrivals == leg + 1 && state.completions == leg + 1, "One delivery per harbor \(leg)")
        }
        print("Journey powers: \(checks - failures.count)/\(checks) checks passed")
        for issue in failures { print("FAIL", issue) }
        if !failures.isEmpty { exit(1) }
    }
}
'''
# The base project has no power inputs. Replay the identical gestures there.
if 'voicePower:' not in race:
    checks = checks.replace(', voicePower: powered','').replace(', voicePower:true','')
if 'starCushion:' not in space:
    checks = checks.replace(', starCushion:powered','').replace(', starCushion:true','')
if not magnet:
    checks = checks.replace('NativeTreasureMagnet.release(state.goal, on:voyage, powered:true)', 'voyage.pointerUp(state.goal)')
    checks = checks.replace('NativeTreasureMagnet.release(', 'sea.pointerUp(').replace(', on:sea, powered:powered','').replace(', on:sea, powered:true','')
with tempfile.TemporaryDirectory(prefix='sona-journey-') as work:
    test = Path(work) / 'JourneyChecks.swift'
    test.write_text('\n'.join((race, space, motion, magnet, checks)))
    exe = test.with_suffix('')
    subprocess.run(['xcrun','swiftc','-parse-as-library','-module-cache-path',str(Path(work)/'cache'),str(test),'-o',str(exe)],check=True)
    result = subprocess.run([str(exe), str(rules/'Rules')])
    if result.returncode: sys.exit(result.returncode)

for name in ('NativeRaceBoard','NativeSpaceFlightBoard','NativeTreasureBoard'):
    assert '?.hasVoicePower == true' in (src / (name + '.swift')).read_text(), name + ' must gate the power'
