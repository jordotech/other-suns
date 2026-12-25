import Testing
@testable import OrreryKit

@Test func aTwistStartsPastEightDegreesAndThenFollowsTheFingers() throws {
    var twist = Twist()
    #expect(twist.turn(to: 0.1) == nil)
    #expect(twist.turn(to: 0.2) == 0)
    let step = twist.turn(to: 0.25)
    #expect(abs(try #require(step) - 0.05) < 1e-12)
}

@Test func anAngleThatIsNotANumberIsSkippedAndTheTwistGoesOn() throws {
    var twist = Twist()
    #expect(twist.turn(to: .nan) == nil)
    #expect(twist.turn(to: 0.1) == nil) // still short of the first few degrees
    #expect(twist.turn(to: 0.2) == 0)
    #expect(twist.turn(to: .nan) == nil)
    let step = twist.turn(to: 0.3)
    #expect(abs(try #require(step) - 0.1) < 1e-12)
}
