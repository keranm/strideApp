//
//  FormGuide.swift
//  How to change each thing, in plain physical steps. A target on its own
//  ("lighter steps") doesn't say what to do with your body; these do.
//
//  "Light" here means quiet, not a body weight: any runner lands quieter with
//  shorter, quicker steps, a bent knee and the foot under the hips.
//

import Foundation

nonisolated struct FormGuide: Sendable {
    let title: String
    let what: String
    let why: String
    let how: [String]
    let drill: String
    let feel: String

    static func `for`(_ id: String) -> FormGuide? { all[id] }

    static let all: [String: FormGuide] = [
        "cadence": FormGuide(
            title: "More steps, each one shorter",
            what: "Cadence is how many times your feet touch the belt in a minute. Yours is low for the speed you run, so each step has to reach a long way forward to keep up with the belt.",
            why: "Raising it by 5 to 10% shortens each step, which brings your foot down closer under you and takes load off the knees and hips (Heiderscheit and colleagues, 2011). Most of the other numbers improve with it, without having to think about them.",
            how: [
                "Keep the belt speed the same. Only the steps change: shorter, and more of them.",
                "Let the phone's click set the beat, and put a foot down on every click.",
                "Shorten the swing forward, not the push back. Think of your feet tapping down, not reaching out.",
                "Drive your elbows back a little quicker. Your legs follow your arms.",
            ],
            drill: "Every few minutes, run one minute to the click at the aim the app gives you (about 5% above your usual at that speed), then a minute without it, trying to keep the same beat.",
            feel: "Steps feel short, almost shuffly, at first. The sound of each landing gets quieter. That's right; it settles within a couple of weeks."),
        "head": FormGuide(
            title: "Eyes on the wall ahead",
            what: "Your head tips forward, well ahead of your shoulders, usually from looking down at the console or the belt.",
            why: "A dropped head rounds the upper back, which restricts breathing on climbs and puts your lean in your neck instead of your whole body.",
            how: [
                "Put a piece of tape on the wall in front of the treadmill at eye height. Look at it, not the console.",
                "Glance down at the screen when you need to, then straight back to the tape.",
                "Slide your chin back, as if making a double chin, rather than tucking it down.",
                "Imagine a string from the top of your head pulling you up tall.",
            ],
            drill: "For the first minute of every five, eyes only on the tape. Check the console at the change.",
            feel: "Your chest feels more open and breathing easier. Your neck stops aching after long runs."),
        "shin": FormGuide(
            title: "Land with your foot under you",
            what: "When your foot lands, it's out in front of your knee, so your shin slopes forward. That's overstriding: the heel lands first and acts as a brake on every step.",
            why: "Each braking landing sends a jolt up the leg and slows you, so you have to push harder to keep up with the belt.",
            how: [
                "Fix cadence first: shorter, quicker steps bring the foot back under you on their own.",
                "As your leg swings forward, start bringing the foot down sooner. Let it fall rather than reach.",
                "Aim for the foot to touch down roughly under your knee, with the knee slightly bent.",
                "Think about pushing the belt back behind you, not pulling it towards you.",
            ],
            drill: "Run 30 seconds to the click while listening to your feet: a slap or thud means reaching; a soft pat means the foot is under you. Then 90 seconds easy, and repeat a few times.",
            feel: "Less thud, less jar up the shin and knee. Steps feel smaller and quicker."),
        "bounce": FormGuide(
            title: "Run forward, not up",
            what: "Your hips rise and fall a lot with each step. The energy that lifts you up is energy not moving you forward, and the drop from each bounce lands on your legs.",
            why: "Less bounce means less impact on each landing and less effort for the same speed.",
            how: [
                "Quicker, shorter steps: there's less time in the air, so less height to fall from.",
                "Imagine running under a low ceiling and keeping your head level with it.",
                "Push back with each foot rather than up.",
            ],
            drill: "Watch the top of the console against the wall behind it. Try to keep your eye line steady for a minute at a time.",
            feel: "Smoother, quieter running. The console stops bobbing in your view."),
        "trunk": FormGuide(
            title: "Lean from the ankles",
            what: "How far your body tips forward from the hips up. Too upright and you push against yourself; bent at the waist and you fold up.",
            why: "A slight lean from the ankles, with the body straight, lets gravity help you forward, especially on a hill.",
            how: [
                "Stand tall first, hips under your shoulders.",
                "Tip your whole body forward a little from the ankles, as if starting to fall, without bending at the waist.",
                "On a hill, lean a little more into it, still from the ankles.",
            ],
            drill: "Before you start, stand on the floor and lean forward from the ankles until you have to take a step. That's the feeling to run with, only smaller.",
            feel: "Like being gently pulled forward. Your lower back stays relaxed."),
        "knee": FormGuide(
            title: "Soft knees as you land",
            what: "How bent your knee is when your foot touches down. A straight knee at landing passes the jolt straight up the leg.",
            why: "A slightly bent knee works like a spring and absorbs the landing.",
            how: [
                "Land with your foot closer under you: a foot out in front lands with a straighter knee.",
                "Let the knee give a little as the foot touches, and listen for a quiet landing.",
            ],
            drill: "For one minute in every five, run as quietly as you can. Quicker, shorter steps get you there; pushing up doesn't.",
            feel: "Landings feel cushioned rather than jarring."),
    ]
}
