import UIKit
import SceneKit

final class GameViewController: UIViewController, SCNSceneRendererDelegate {

    // MARK: - Types
    private enum SpawnItem: String, CaseIterable {
        case cube = "Cube"
        case sphere = "Sphere"
        case cylinder = "Cylinder"
        case cone = "Cone"
        case torus = "Torus"
        case capsule = "Capsule"
        case pipe = "Steel Pipe"
        case brick = "Brick Block"
        case metalBlock = "Metal Block"
        case glassBlock = "Glass Block"
        case crate = "Wooden Crate"
        case largeCrate = "Heavy Crate"
        case barrel = "Explosive Barrel"
        case toxicBarrel = "Toxic Barrel"

        case citizen = "Citizen"
        case zombie = "Zombie"
        case armedNpc = "Armed NPC"

        case physgun = "Physgun"
        case crowbar = "Crowbar"
        case pistol = "Pistol"
        case shotgun = "Shotgun"

        var isWeapon: Bool {
            switch self {
            case .physgun, .crowbar, .pistol, .shotgun: return true
            default: return false
            }
        }

        var isNpc: Bool {
            switch self {
            case .citizen, .zombie, .armedNpc: return true
            default: return false
            }
        }

        var badge: String {
            switch self {
            case .cube: return "BLK"
            case .sphere: return "SPH"
            case .cylinder: return "CYL"
            case .cone: return "CON"
            case .torus: return "TRS"
            case .capsule: return "CPS"
            case .pipe: return "PIP"
            case .brick: return "BRK"
            case .metalBlock: return "MTL"
            case .glassBlock: return "GLS"
            case .crate: return "BOX"
            case .largeCrate: return "BGX"
            case .barrel: return "TNT"
            case .toxicBarrel: return "TOX"
            case .citizen: return "NPC"
            case .zombie: return "ZMB"
            case .armedNpc: return "GUN"
            case .physgun: return "PHY"
            case .crowbar: return "CRW"
            case .pistol: return "PST"
            case .shotgun: return "SHT"
            }
        }
    }

    private struct NpcData {
        let node: SCNNode
        var hp: Float
        let isZombie: Bool
        let isArmed: Bool
        var walkPhase: Float = 0
    }

    private struct PropData {
        let node: SCNNode
        let kind: SpawnItem
        var hp: Float
        var frozen: Bool = false
    }

    // MARK: - Scene & Player
    private var sceneView: SCNView!
    private var scene: SCNScene!
    private var cameraNode: SCNNode!
    private var weaponRoot: SCNNode!
    private var physBeamNode: SCNNode?
    private var waterNode: SCNNode!

    private var playerPos = SCNVector3(0, 1.8, 12)
    private var yaw: Float = 0
    private var pitch: Float = -0.08
    private let playerEyeHeight: Float = 1.75
    private var moveInput = CGPoint.zero
    private var isPausedGame = false
    private var isInMainMenu = true

    // Settings
    private var fpsLock: Int = 60
    private var bigTopLeftFireButton: Bool = false

    // Weapon & Physgun state
    private var slots: [SpawnItem?] = [.physgun, .crowbar, .pistol, .shotgun, .barrel, .crate]
    private var selectedSlot: Int = 0
    private var weaponSwingProgress: Float = 0
    private var weaponRecoil: Float = 0
    private var heldPropNode: SCNNode?
    private var heldDistance: Float = 4.2
    private var walkBobPhase: Float = 0

    // Dynamic joystick tracking
    private var stickOrigin: CGPoint?
    private var stickTouchId: ObjectIdentifier?

    // Entities
    private var npcs: [NpcData] = []
    private var props: [PropData] = []
    private var menuItemToButtonMap: [Int: SpawnItem] = [:]

    // UI
    private var hudContainer: UIView!
    private var fpsLabel: UILabel!
    private var pauseButton: UIButton!
    private var slotButtons: [UIButton] = []
    private var plusButton: UIButton!
    private var spawnActionButton: UIButton!
    private var actionButton: UIButton!
    private var bigFireButton: UIButton!

    private var stickBaseView: UIView!
    private var stickKnobView: UIView!
    private var stickBaseLeftConstraint: NSLayoutConstraint!
    private var stickBaseTopConstraint: NSLayoutConstraint!

    private var mainMenuOverlay: UIView?
    private var settingsOverlay: UIView?
    private var controlsSettingsOverlay: UIView?
    private var spawnMenuOverlay: UIView?
    private var pauseMenuOverlay: UIView?

    // FPS tracking
    private var lastRenderTime: TimeInterval = 0
    private var frameAccumulator: TimeInterval = 0
    private var frameCounter: Int = 0

    // MARK: - Lifecycle
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        setupScene()
        setupCameraAndWeapon()
        setupWorld()
        setupInitialEntities()
        setupHUD()
        setupGestures()
        showMainMenu()

        lastRenderTime = CACurrentMediaTime()
    }

    override var prefersStatusBarHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .allButUpsideDown }

    // MARK: - Scene Setup
    private func setupScene() {
        sceneView = SCNView(frame: view.bounds)
        sceneView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        sceneView.backgroundColor = UIColor(red: 0.45, green: 0.72, blue: 0.95, alpha: 1.0)
        sceneView.preferredFramesPerSecond = fpsLock
        sceneView.rendersContinuously = true
        sceneView.antialiasingMode = .multisampling2X
        sceneView.delegate = self
        sceneView.allowsCameraControl = false
        view.addSubview(sceneView)

        scene = SCNScene()
        scene.physicsWorld.gravity = SCNVector3(0, -14.0, 0)
        sceneView.scene = scene

        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 550
        ambient.light?.color = UIColor(white: 0.95, alpha: 1.0)
        scene.rootNode.addChildNode(ambient)

        let sun = SCNNode()
        sun.light = SCNLight()
        sun.light?.type = .directional
        sun.light?.intensity = 1100
        sun.light?.castsShadow = true
        sun.light?.shadowSampleCount = 2
        let sunPitch: Float = -Float.pi / 3.2
        let sunYaw: Float = Float.pi / 5.0
        sun.eulerAngles = SCNVector3(sunPitch, sunYaw, 0)
        scene.rootNode.addChildNode(sun)
    }

    private func setupCameraAndWeapon() {
        cameraNode = SCNNode()
        cameraNode.camera = SCNCamera()
        cameraNode.camera?.zNear = 0.05
        cameraNode.camera?.zFar = 220
        cameraNode.camera?.fieldOfView = 72
        cameraNode.position = playerPos
        scene.rootNode.addChildNode(cameraNode)
        sceneView.pointOfView = cameraNode

        weaponRoot = SCNNode()
        weaponRoot.position = SCNVector3(0.34, -0.32, -0.62)
        cameraNode.addChildNode(weaponRoot)
        rebuildWeaponModel()
    }

    // MARK: - World: Grass, Blades, Deep Pool + Ladder
    private func setupWorld() {
        let groundGeo = SCNBox(width: 90, height: 2, length: 90, chamferRadius: 0)
        let groundMat = SCNMaterial()
        groundMat.diffuse.contents = UIColor(red: 0.20, green: 0.56, blue: 0.18, alpha: 1.0)
        groundMat.roughness.contents = 0.9
        groundGeo.materials = [groundMat]

        let groundNode = SCNNode(geometry: groundGeo)
        groundNode.position = SCNVector3(0, -1.0, 0)
        groundNode.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
        scene.rootNode.addChildNode(groundNode)

        let grassMat = SCNMaterial()
        grassMat.diffuse.contents = UIColor(red: 0.28, green: 0.72, blue: 0.22, alpha: 1.0)
        let bladeGeo = SCNBox(width: 0.05, height: 0.42, length: 0.02, chamferRadius: 0)
        bladeGeo.materials = [grassMat]

        let grassCluster = SCNNode()
        for i in 0..<180 {
            let fi = Float(i)
            let angle: Float = fi * 2.39996
            let frac: Float = fi / 180.0
            let radius: Float = sqrt(frac) * 38.0
            let gx: Float = cos(angle) * radius
            let gz: Float = sin(angle) * radius

            let nearPoolX = abs(gx + 8.0) < 4.8
            let nearPoolZ = abs(gz - 2.0) < 6.8
            if nearPoolX && nearPoolZ { continue }

            let tuft = SCNNode()
            tuft.position = SCNVector3(gx, 0, gz)
            for b in 0..<3 {
                let fb = Float(b - 1)
                let blade = SCNNode(geometry: bladeGeo)
                let bx: Float = fb * 0.04
                blade.position = SCNVector3(bx, 0.2, 0)
                let rotX: Float = fb * 0.22
                let rotY: Float = Float(b) * 0.7
                blade.eulerAngles = SCNVector3(rotX, rotY, 0.12)
                tuft.addChildNode(blade)
            }
            grassCluster.addChildNode(tuft)
        }
        scene.rootNode.addChildNode(grassCluster)

        buildPoolWithLadder(at: SCNVector3(-8.0, 0.0, 2.0))
    }

    private func buildPoolWithLadder(at center: SCNVector3) {
        let poolW: CGFloat = 8.0
        let poolL: CGFloat = 12.0
        let poolDepth: Float = 3.4
        let wallThick: CGFloat = 0.5
        let halfDepth: Float = poolDepth * 0.5
        let halfW: Float = 4.0
        let halfL: Float = 6.0
        let halfThick: Float = 0.25

        let wallMat = SCNMaterial()
        wallMat.diffuse.contents = UIColor(red: 0.78, green: 0.86, blue: 0.92, alpha: 1.0)

        let bottomGeo = SCNBox(width: poolW, height: 0.4, length: poolL, chamferRadius: 0)
        bottomGeo.materials = [wallMat]
        let bottomNode = SCNNode(geometry: bottomGeo)
        let bottomY: Float = -poolDepth - 0.2
        bottomNode.position = SCNVector3(center.x, bottomY, center.z)
        bottomNode.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
        scene.rootNode.addChildNode(bottomNode)

        let nsWidth: CGFloat = poolW + wallThick * 2.0
        let sideNSGeo = SCNBox(width: nsWidth, height: CGFloat(poolDepth), length: wallThick, chamferRadius: 0)
        sideNSGeo.materials = [wallMat]

        let northWall = SCNNode(geometry: sideNSGeo)
        let northZ: Float = center.z - halfL - halfThick
        northWall.position = SCNVector3(center.x, -halfDepth, northZ)
        northWall.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
        scene.rootNode.addChildNode(northWall)

        let southWall = SCNNode(geometry: sideNSGeo)
        let southZ: Float = center.z + halfL + halfThick
        southWall.position = SCNVector3(center.x, -halfDepth, southZ)
        southWall.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
        scene.rootNode.addChildNode(southWall)

        let sideEWGeo = SCNBox(width: wallThick, height: CGFloat(poolDepth), length: poolL, chamferRadius: 0)
        sideEWGeo.materials = [wallMat]

        let westWall = SCNNode(geometry: sideEWGeo)
        let westX: Float = center.x - halfW - halfThick
        westWall.position = SCNVector3(westX, -halfDepth, center.z)
        westWall.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
        scene.rootNode.addChildNode(westWall)

        let eastWall = SCNNode(geometry: sideEWGeo)
        let eastX: Float = center.x + halfW + halfThick
        eastWall.position = SCNVector3(eastX, -halfDepth, center.z)
        eastWall.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
        scene.rootNode.addChildNode(eastWall)

        let waterH: CGFloat = CGFloat(poolDepth - 0.25)
        let waterGeo = SCNBox(width: poolW - 0.1, height: waterH, length: poolL - 0.1, chamferRadius: 0)
        let waterMat = SCNMaterial()
        waterMat.diffuse.contents = UIColor(red: 0.10, green: 0.58, blue: 0.92, alpha: 0.52)
        waterMat.transparency = 0.52
        waterGeo.materials = [waterMat]

        waterNode = SCNNode(geometry: waterGeo)
        let waterY: Float = -Float(waterH) * 0.5
        waterNode.position = SCNVector3(center.x, waterY, center.z)
        scene.rootNode.addChildNode(waterNode)

        let ladderMat = SCNMaterial()
        ladderMat.diffuse.contents = UIColor(white: 0.85, alpha: 1.0)
        ladderMat.metalness.contents = 0.7

        let railH: CGFloat = CGFloat(poolDepth + 0.7)
        let railGeo = SCNCylinder(radius: 0.04, height: railH)
        railGeo.materials = [ladderMat]

        let ladderGroup = SCNNode()
        let ladderX: Float = center.x + halfW - 0.45
        let ladderY: Float = -halfDepth + 0.35
        let ladderZ: Float = center.z + 2.5
        ladderGroup.position = SCNVector3(ladderX, ladderY, ladderZ)

        let leftRail = SCNNode(geometry: railGeo)
        leftRail.position = SCNVector3(0, 0, -0.35)
        let rightRail = SCNNode(geometry: railGeo)
        rightRail.position = SCNVector3(0, 0, 0.35)
        ladderGroup.addChildNode(leftRail)
        ladderGroup.addChildNode(rightRail)

        let stepGeo = SCNCylinder(radius: 0.025, height: 0.7)
        stepGeo.materials = [ladderMat]
        let stepRotX: Float = Float.pi * 0.5
        for s in 0..<8 {
            let step = SCNNode(geometry: stepGeo)
            step.eulerAngles = SCNVector3(stepRotX, 0, 0)
            let stepY: Float = -halfDepth + 0.45 + Float(s) * 0.42
            step.position = SCNVector3(-0.18, stepY, 0)
            ladderGroup.addChildNode(step)
        }
        scene.rootNode.addChildNode(ladderGroup)
    }

    private func setupInitialEntities() {
        spawnEntity(.crate, at: SCNVector3(2.5, 0.6, 5.0))
        spawnEntity(.barrel, at: SCNVector3(4.5, 0.7, 4.0))
        spawnEntity(.cube, at: SCNVector3(0.5, 0.6, 4.0))
        spawnEntity(.citizen, at: SCNVector3(6.0, 0, 2.0))
        spawnEntity(.zombie, at: SCNVector3(8.5, 0, -2.0))
        spawnEntity(.armedNpc, at: SCNVector3(10.5, 0, 1.0))
    }

    // MARK: - Weapon Models (Styled to Reference Images)
    private func rebuildWeaponModel() {
        weaponRoot.childNodes.forEach { $0.removeFromParentNode() }
        let active = slots[selectedSlot] ?? .physgun
        let cylPitch: Float = Float.pi * 0.5

        switch active {
        case .physgun:
            let shellMat = SCNMaterial()
            shellMat.diffuse.contents = UIColor(white: 0.34, alpha: 1.0)
            shellMat.metalness.contents = 0.55
            shellMat.roughness.contents = 0.45

            let darkFrameMat = SCNMaterial()
            darkFrameMat.diffuse.contents = UIColor(white: 0.16, alpha: 1.0)
            darkFrameMat.metalness.contents = 0.7

            let cyanCoreMat = SCNMaterial()
            cyanCoreMat.diffuse.contents = UIColor(red: 0.25, green: 0.92, blue: 1.0, alpha: 1.0)
            cyanCoreMat.emission.contents = UIColor(red: 0.12, green: 0.85, blue: 1.0, alpha: 1.0)

            // Rear housing & rear grip handle
            let rearBody = SCNNode(geometry: SCNBox(width: 0.12, height: 0.13, length: 0.22, chamferRadius: 0.02))
            rearBody.position = SCNVector3(0, 0.01, 0.04)
            rearBody.geometry?.materials = [shellMat]
            weaponRoot.addChildNode(rearBody)

            let rearHandle = SCNNode(geometry: SCNCylinder(radius: 0.02, height: 0.14))
            rearHandle.eulerAngles = SCNVector3(cylPitch, 0, 0)
            rearHandle.position = SCNVector3(0, -0.02, 0.18)
            rearHandle.geometry?.materials = [darkFrameMat]
            weaponRoot.addChildNode(rearHandle)

            // Glowing cyan energy core + ribs
            let core = SCNNode(geometry: SCNCylinder(radius: 0.042, height: 0.22))
            core.eulerAngles = SCNVector3(cylPitch, 0, 0)
            core.position = SCNVector3(0, 0.015, -0.14)
            core.geometry?.materials = [cyanCoreMat]
            weaponRoot.addChildNode(core)

            for r in 0..<4 {
                let rib = SCNNode(geometry: SCNBox(width: 0.014, height: 0.014, length: 0.24, chamferRadius: 0.003))
                let ang = Float(r) * (Float.pi * 0.5) + 0.4
                let rx = cos(ang) * 0.048
                let ry = 0.015 + sin(ang) * 0.048
                rib.position = SCNVector3(rx, ry, -0.14)
                rib.geometry?.materials = [darkFrameMat]
                weaponRoot.addChildNode(rib)
            }

            // Front emitter ring + 3 curved prongs
            let ring = SCNNode(geometry: SCNTorus(ringRadius: 0.062, pipeRadius: 0.013))
            ring.eulerAngles = SCNVector3(cylPitch, 0, 0)
            ring.position = SCNVector3(0, 0.015, -0.26)
            ring.geometry?.materials = [darkFrameMat]
            weaponRoot.addChildNode(ring)

            let prongOffsets: [(Float, Float, Float)] = [
                (0.0, 0.075, -0.35),
                (-0.065, -0.045, -0.35),
                (0.065, -0.045, -0.35)
            ]
            for (px, py, pz) in prongOffsets {
                let prongBase = SCNNode(geometry: SCNBox(width: 0.018, height: 0.018, length: 0.16, chamferRadius: 0.004))
                prongBase.position = SCNVector3(px, py, pz)
                prongBase.geometry?.materials = [shellMat]
                weaponRoot.addChildNode(prongBase)

                let prongTip = SCNNode(geometry: SCNBox(width: 0.016, height: 0.016, length: 0.09, chamferRadius: 0.003))
                prongTip.position = SCNVector3(px * 0.72, py * 0.72, pz - 0.10)
                prongTip.eulerAngles = SCNVector3(0, 0, 0)
                prongTip.geometry?.materials = [darkFrameMat]
                weaponRoot.addChildNode(prongTip)
            }

        case .crowbar:
            let crimsonMat = SCNMaterial()
            crimsonMat.diffuse.contents = UIColor(red: 0.58, green: 0.11, blue: 0.10, alpha: 1.0)
            crimsonMat.roughness.contents = 0.45

            let steelMat = SCNMaterial()
            steelMat.diffuse.contents = UIColor(white: 0.42, alpha: 1.0)
            steelMat.metalness.contents = 0.8
            steelMat.roughness.contents = 0.28

            // Main red-brown shaft
            let shaft = SCNNode(geometry: SCNCylinder(radius: 0.016, height: 0.44))
            shaft.eulerAngles = SCNVector3(cylPitch - 0.14, 0, 0)
            shaft.position = SCNVector3(0, -0.01, -0.14)
            shaft.geometry?.materials = [crimsonMat]
            weaponRoot.addChildNode(shaft)

            // Steel rear pry tip
            let rearTip = SCNNode(geometry: SCNBox(width: 0.032, height: 0.018, length: 0.09, chamferRadius: 0.004))
            rearTip.position = SCNVector3(0, 0.02, 0.09)
            rearTip.eulerAngles = SCNVector3(-0.35, 0, 0)
            rearTip.geometry?.materials = [steelMat]
            weaponRoot.addChildNode(rearTip)

            // Curved front hook tip
            let frontElbow = SCNNode(geometry: SCNCylinder(radius: 0.017, height: 0.11))
            frontElbow.eulerAngles = SCNVector3(0.45, 0, 0)
            frontElbow.position = SCNVector3(0, 0.015, -0.37)
            frontElbow.geometry?.materials = [steelMat]
            weaponRoot.addChildNode(frontElbow)

            let frontClaw = SCNNode(geometry: SCNBox(width: 0.032, height: 0.018, length: 0.09, chamferRadius: 0.004))
            frontClaw.position = SCNVector3(0, 0.055, -0.43)
            frontClaw.eulerAngles = SCNVector3(0.15, 0, 0)
            frontClaw.geometry?.materials = [steelMat]
            weaponRoot.addChildNode(frontClaw)

        case .pistol:
            let silverSlideMat = SCNMaterial()
            silverSlideMat.diffuse.contents = UIColor(white: 0.72, alpha: 1.0)
            silverSlideMat.metalness.contents = 0.65
            silverSlideMat.roughness.contents = 0.3

            let darkFrameMat = SCNMaterial()
            darkFrameMat.diffuse.contents = UIColor(white: 0.16, alpha: 1.0)
            darkFrameMat.metalness.contents = 0.7

            let tritiumMat = SCNMaterial()
            tritiumMat.diffuse.contents = UIColor(red: 0.25, green: 1.0, blue: 0.35, alpha: 1.0)
            tritiumMat.emission.contents = UIColor(red: 0.15, green: 1.0, blue: 0.25, alpha: 1.0)

            // Silver slide & heavy muzzle shroud
            let slide = SCNNode(geometry: SCNBox(width: 0.052, height: 0.062, length: 0.24, chamferRadius: 0.012))
            slide.position = SCNVector3(0, 0.032, -0.10)
            slide.geometry?.materials = [silverSlideMat]
            weaponRoot.addChildNode(slide)

            let muzzleBlock = SCNNode(geometry: SCNBox(width: 0.062, height: 0.072, length: 0.065, chamferRadius: 0.01))
            muzzleBlock.position = SCNVector3(0, 0.028, -0.22)
            muzzleBlock.geometry?.materials = [darkFrameMat]
            weaponRoot.addChildNode(muzzleBlock)

            // Grip & hammer
            let grip = SCNNode(geometry: SCNBox(width: 0.048, height: 0.15, length: 0.072, chamferRadius: 0.01))
            grip.position = SCNVector3(0, -0.052, 0.0)
            grip.eulerAngles = SCNVector3(-0.22, 0, 0)
            grip.geometry?.materials = [darkFrameMat]
            weaponRoot.addChildNode(grip)

            let hammer = SCNNode(geometry: SCNBox(width: 0.016, height: 0.026, length: 0.022, chamferRadius: 0.004))
            hammer.position = SCNVector3(0, 0.045, 0.03)
            hammer.geometry?.materials = [darkFrameMat]
            weaponRoot.addChildNode(hammer)

            // Green tritium sight dots (rear 2 + front 1)
            for sx: Float in [-0.014, 0.014] {
                let rearDot = SCNNode(geometry: SCNBox(width: 0.007, height: 0.007, length: 0.008, chamferRadius: 0.001))
                rearDot.position = SCNVector3(sx, 0.066, 0.005)
                rearDot.geometry?.materials = [tritiumMat]
                weaponRoot.addChildNode(rearDot)
            }
            let frontDot = SCNNode(geometry: SCNBox(width: 0.007, height: 0.007, length: 0.008, chamferRadius: 0.001))
            frontDot.position = SCNVector3(0, 0.068, -0.23)
            frontDot.geometry?.materials = [tritiumMat]
            weaponRoot.addChildNode(frontDot)

        case .shotgun:
            let bluedSteelMat = SCNMaterial()
            bluedSteelMat.diffuse.contents = UIColor(white: 0.22, alpha: 1.0)
            bluedSteelMat.metalness.contents = 0.8
            bluedSteelMat.roughness.contents = 0.28

            let walnutMat = SCNMaterial()
            walnutMat.diffuse.contents = UIColor(red: 0.44, green: 0.23, blue: 0.10, alpha: 1.0)
            walnutMat.roughness.contents = 0.55

            // Long blued barrel + magazine tube
            let barrel = SCNNode(geometry: SCNCylinder(radius: 0.02, height: 0.56))
            barrel.eulerAngles = SCNVector3(cylPitch, 0, 0)
            barrel.position = SCNVector3(0, 0.036, -0.24)
            barrel.geometry?.materials = [bluedSteelMat]
            weaponRoot.addChildNode(barrel)

            let magTube = SCNNode(geometry: SCNCylinder(radius: 0.017, height: 0.44))
            magTube.eulerAngles = SCNVector3(cylPitch, 0, 0)
            magTube.position = SCNVector3(0, 0.012, -0.20)
            magTube.geometry?.materials = [bluedSteelMat]
            weaponRoot.addChildNode(magTube)

            // Receiver
            let receiver = SCNNode(geometry: SCNBox(width: 0.056, height: 0.072, length: 0.16, chamferRadius: 0.01))
            receiver.position = SCNVector3(0, 0.022, -0.02)
            receiver.geometry?.materials = [bluedSteelMat]
            weaponRoot.addChildNode(receiver)

            // Ribbed walnut pump forend
            let forend = SCNNode(geometry: SCNCylinder(radius: 0.034, height: 0.16))
            forend.eulerAngles = SCNVector3(cylPitch, 0, 0)
            forend.position = SCNVector3(0, 0.012, -0.26)
            forend.geometry?.materials = [walnutMat]
            weaponRoot.addChildNode(forend)

            for r in 0..<6 {
                let rib = SCNNode(geometry: SCNTorus(ringRadius: 0.035, pipeRadius: 0.004))
                rib.eulerAngles = SCNVector3(cylPitch, 0, 0)
                let rz: Float = -0.32 + Float(r) * 0.024
                rib.position = SCNVector3(0, 0.012, rz)
                rib.geometry?.materials = [walnutMat]
                weaponRoot.addChildNode(rib)
            }

            // Walnut stock
            let stock = SCNNode(geometry: SCNBox(width: 0.052, height: 0.095, length: 0.26, chamferRadius: 0.015))
            stock.position = SCNVector3(0, -0.015, 0.18)
            stock.eulerAngles = SCNVector3(-0.14, 0, 0)
            stock.geometry?.materials = [walnutMat]
            weaponRoot.addChildNode(stock)

        default:
            break
        }
    }

    // MARK: - Spawning Blocks, Props, NPCs, Weapons
    private func spawnEntity(_ item: SpawnItem, at pos: SCNVector3) {
        if item.isWeapon {
            if let emptyIdx = slots.firstIndex(where: { $0 == nil }) {
                slots[emptyIdx] = item
                selectedSlot = emptyIdx
            } else {
                slots[selectedSlot] = item
            }
            refreshSlotButtons()
            rebuildWeaponModel()
            return
        }

        if item.isNpc {
            let npcNode = buildNpcNode(type: item)
            let ny: Float = max(0, pos.y)
            npcNode.position = SCNVector3(pos.x, ny, pos.z)
            scene.rootNode.addChildNode(npcNode)
            let npcHp: Float = (item == .zombie) ? 80 : 60
            npcs.append(NpcData(
                node: npcNode,
                hp: npcHp,
                isZombie: item == .zombie,
                isArmed: item == .armedNpc
            ))
            return
        }

        let propNode = SCNNode()
        propNode.position = pos
        var hp: Float = 50
        var mass: CGFloat = 1.8

        switch item {
        case .cube:
            let geo = SCNBox(width: 1.0, height: 1.0, length: 1.0, chamferRadius: 0.03)
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor.systemBlue
            geo.materials = [mat]
            propNode.geometry = geo
            propNode.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)

        case .sphere:
            let geo = SCNSphere(radius: 0.55)
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor.systemTeal
            geo.materials = [mat]
            propNode.geometry = geo
            propNode.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)

        case .cylinder:
            let geo = SCNCylinder(radius: 0.45, height: 1.1)
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor.systemPurple
            geo.materials = [mat]
            propNode.geometry = geo
            propNode.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)

        case .cone:
            let geo = SCNCone(topRadius: 0.02, bottomRadius: 0.55, height: 1.1)
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor.systemOrange
            geo.materials = [mat]
            propNode.geometry = geo
            propNode.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)

        case .torus:
            let geo = SCNTorus(ringRadius: 0.55, pipeRadius: 0.18)
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor.systemPink
            geo.materials = [mat]
            propNode.geometry = geo
            propNode.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
            mass = 1.2

        case .capsule:
            let geo = SCNCapsule(capRadius: 0.35, height: 1.25)
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor.systemIndigo
            geo.materials = [mat]
            propNode.geometry = geo
            propNode.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
            mass = 1.5

        case .pipe:
            let geo = SCNCylinder(radius: 0.22, height: 2.2)
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor(white: 0.55, alpha: 1.0)
            mat.metalness.contents = 0.75
            geo.materials = [mat]
            propNode.geometry = geo
            propNode.eulerAngles = SCNVector3(0, 0, Float.pi * 0.5)
            propNode.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
            mass = 2.0

        case .brick:
            let geo = SCNBox(width: 1.2, height: 0.55, length: 0.65, chamferRadius: 0.02)
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor(red: 0.68, green: 0.24, blue: 0.18, alpha: 1.0)
            geo.materials = [mat]
            propNode.geometry = geo
            propNode.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
            mass = 1.6

        case .metalBlock:
            let geo = SCNBox(width: 1.15, height: 1.15, length: 1.15, chamferRadius: 0.02)
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor(white: 0.38, alpha: 1.0)
            mat.metalness.contents = 0.85
            mat.roughness.contents = 0.25
            geo.materials = [mat]
            propNode.geometry = geo
            propNode.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
            hp = 120
            mass = 4.5

        case .glassBlock:
            let geo = SCNBox(width: 1.1, height: 1.1, length: 1.1, chamferRadius: 0.02)
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor(red: 0.65, green: 0.90, blue: 1.0, alpha: 0.45)
            mat.transparency = 0.45
            geo.materials = [mat]
            propNode.geometry = geo
            propNode.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
            hp = 10
            mass = 1.1

        case .crate:
            let geo = SCNBox(width: 1.1, height: 1.1, length: 1.1, chamferRadius: 0.02)
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor(red: 0.66, green: 0.43, blue: 0.20, alpha: 1.0)
            geo.materials = [mat]
            propNode.geometry = geo
            propNode.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
            hp = 25
            mass = 1.4

        case .largeCrate:
            let geo = SCNBox(width: 1.8, height: 1.8, length: 1.8, chamferRadius: 0.03)
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor(red: 0.54, green: 0.34, blue: 0.15, alpha: 1.0)
            geo.materials = [mat]
            propNode.geometry = geo
            propNode.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
            hp = 55
            mass = 3.6

        case .barrel:
            let geo = SCNCylinder(radius: 0.48, height: 1.25)
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor.systemRed
            geo.materials = [mat]
            propNode.geometry = geo
            propNode.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
            hp = 20
            mass = 2.5

        case .toxicBarrel:
            let geo = SCNCylinder(radius: 0.48, height: 1.25)
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor(red: 0.45, green: 0.85, blue: 0.15, alpha: 1.0)
            geo.materials = [mat]
            propNode.geometry = geo
            propNode.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
            hp = 20
            mass = 2.5

        default:
            break
        }

        propNode.physicsBody?.mass = mass
        propNode.name = "prop"
        scene.rootNode.addChildNode(propNode)
        props.append(PropData(node: propNode, kind: item, hp: hp))
    }

    private func buildNpcNode(type: SpawnItem) -> SCNNode {
        let root = SCNNode()
        root.name = "npc"

        let shirtColor: UIColor
        switch type {
        case .zombie: shirtColor = UIColor(red: 0.34, green: 0.48, blue: 0.28, alpha: 1.0)
        case .armedNpc: shirtColor = UIColor(red: 0.22, green: 0.30, blue: 0.52, alpha: 1.0)
        default: shirtColor = UIColor.systemYellow
        }

        let headColor: UIColor = (type == .zombie) ? UIColor(red: 0.55, green: 0.72, blue: 0.45, alpha: 1.0) : UIColor(red: 0.92, green: 0.74, blue: 0.58, alpha: 1.0)

        let bodyMat = SCNMaterial()
        bodyMat.diffuse.contents = shirtColor
        let headMat = SCNMaterial()
        headMat.diffuse.contents = headColor
        let legMat = SCNMaterial()
        legMat.diffuse.contents = UIColor.darkGray

        let torso = SCNNode(geometry: SCNBox(width: 0.55, height: 0.75, length: 0.3, chamferRadius: 0.04))
        torso.position = SCNVector3(0, 1.15, 0)
        torso.geometry?.materials = [bodyMat]
        root.addChildNode(torso)

        let head = SCNNode(geometry: SCNBox(width: 0.42, height: 0.42, length: 0.42, chamferRadius: 0.06))
        head.position = SCNVector3(0, 1.76, 0)
        head.geometry?.materials = [headMat]
        root.addChildNode(head)

        let legGeo = SCNBox(width: 0.2, height: 0.78, length: 0.22, chamferRadius: 0.02)
        legGeo.materials = [legMat]

        let leftLeg = SCNNode(geometry: legGeo)
        leftLeg.name = "leftLeg"
        leftLeg.position = SCNVector3(-0.15, 0.39, 0)
        root.addChildNode(leftLeg)

        let rightLeg = SCNNode(geometry: legGeo)
        rightLeg.name = "rightLeg"
        rightLeg.position = SCNVector3(0.15, 0.39, 0)
        root.addChildNode(rightLeg)

        if type == .armedNpc {
            let gunMat = SCNMaterial()
            gunMat.diffuse.contents = UIColor.black
            let rifle = SCNNode(geometry: SCNBox(width: 0.08, height: 0.1, length: 0.55, chamferRadius: 0.01))
            rifle.position = SCNVector3(0.32, 1.22, 0.32)
            rifle.geometry?.materials = [gunMat]
            root.addChildNode(rifle)
        }

        return root
    }

    // MARK: - Vector Math Helpers
    private func vecDist(_ a: SCNVector3, _ b: SCNVector3) -> Float {
        let dx: Float = a.x - b.x
        let dy: Float = a.y - b.y
        let dz: Float = a.z - b.z
        let sumSq: Float = dx * dx + dy * dy + dz * dz
        return sqrt(sumSq)
    }

    private func vecNorm(_ v: SCNVector3) -> SCNVector3 {
        let sumSq: Float = v.x * v.x + v.y * v.y + v.z * v.z
        let len: Float = sqrt(sumSq)
        guard len > 0.0001 else { return SCNVector3(0, 0, -1) }
        return SCNVector3(v.x / len, v.y / len, v.z / len)
    }

    // MARK: - Weapon Actions & Combat
    @objc private func triggerPrimaryAction() {
        guard !isPausedGame && !isInMainMenu else { return }
        let active = slots[selectedSlot] ?? .physgun

        weaponSwingProgress = 1.0
        weaponRecoil = 1.0

        let origin = cameraNode.presentation.worldPosition
        let forward = vecNorm(cameraNode.presentation.worldFront)

        if active == .physgun {
            if heldPropNode != nil {
                let isFrozen: Bool = props.first(where: { $0.node === heldPropNode })?.frozen ?? false
                heldPropNode?.physicsBody?.isAffectedByGravity = !isFrozen
                heldPropNode = nil
                removePhysBeam()
            } else {
                let endX: Float = origin.x + forward.x * 14.0
                let endY: Float = origin.y + forward.y * 14.0
                let endZ: Float = origin.z + forward.z * 14.0
                let end = SCNVector3(endX, endY, endZ)
                if let hit = scene.rootNode.hitTestWithSegment(from: origin, to: end, options: nil).first,
                   let propNode = findPropRoot(from: hit.node) {
                    heldPropNode = propNode
                    let d: Float = vecDist(origin, propNode.presentation.worldPosition)
                    heldDistance = max(2.2, min(8.0, d))
                    propNode.physicsBody?.velocity = SCNVector3Zero
                    propNode.physicsBody?.angularVelocity = SCNVector4Zero
                    propNode.physicsBody?.isAffectedByGravity = false
                }
            }
            return
        }

        if active == .crowbar {
            let endX: Float = origin.x + forward.x * 3.0
            let endY: Float = origin.y + forward.y * 3.0
            let endZ: Float = origin.z + forward.z * 3.0
            let end = SCNVector3(endX, endY, endZ)
            if let hit = scene.rootNode.hitTestWithSegment(from: origin, to: end, options: nil).first {
                applyHit(atNode: hit.node, impulseDir: forward, force: 9.5, damage: 35)
            }
            return
        }

        if active == .pistol || active == .shotgun {
            let pellets: Int = (active == .shotgun) ? 6 : 1
            let spread: Float = (active == .shotgun) ? 0.07 : 0.008
            let force: Float = (active == .shotgun) ? 11.0 : 6.5
            let dmg: Float = (active == .shotgun) ? 22.0 : 28.0

            for _ in 0..<pellets {
                let dx: Float = forward.x + Float.random(in: -spread...spread)
                let dy: Float = forward.y + Float.random(in: -spread...spread)
                let dz: Float = forward.z + Float.random(in: -spread...spread)
                let dir = vecNorm(SCNVector3(dx, dy, dz))
                let endX: Float = origin.x + dir.x * 65.0
                let endY: Float = origin.y + dir.y * 65.0
                let endZ: Float = origin.z + dir.z * 65.0
                let end = SCNVector3(endX, endY, endZ)

                if let hit = scene.rootNode.hitTestWithSegment(from: origin, to: end, options: nil).first {
                    applyHit(atNode: hit.node, impulseDir: dir, force: force, damage: dmg)
                }
            }
        }
    }

    private func findPropRoot(from node: SCNNode) -> SCNNode? {
        var cur: SCNNode? = node
        while let n = cur {
            if n.name == "prop" { return n }
            cur = n.parent
        }
        return nil
    }

    private func findNpcRoot(from node: SCNNode) -> SCNNode? {
        var cur: SCNNode? = node
        while let n = cur {
            if n.name == "npc" { return n }
            cur = n.parent
        }
        return nil
    }

    private func applyHit(atNode node: SCNNode, impulseDir: SCNVector3, force: Float, damage: Float) {
        if let propNode = findPropRoot(from: node), let pIdx = props.firstIndex(where: { $0.node === propNode }) {
            props[pIdx].hp -= damage
            let fx: Float = impulseDir.x * force
            let fy: Float = impulseDir.y * force + 2.0
            let fz: Float = impulseDir.z * force
            propNode.physicsBody?.applyForce(SCNVector3(fx, fy, fz), asImpulse: true)

            if props[pIdx].hp <= 0 {
                let kind = props[pIdx].kind
                let pos = propNode.presentation.worldPosition
                propNode.removeFromParentNode()
                props.remove(at: pIdx)

                if kind == .barrel || kind == .toxicBarrel {
                    triggerExplosion(at: pos)
                } else if kind == .crate || kind == .largeCrate || kind == .glassBlock {
                    spawnCrateDebris(at: pos)
                }
            }
            return
        }

        if let npcNode = findNpcRoot(from: node), let nIdx = npcs.firstIndex(where: { $0.node === npcNode }) {
            npcs[nIdx].hp -= damage
            npcNode.position.x += impulseDir.x * 0.35
            npcNode.position.z += impulseDir.z * 0.35
            if npcs[nIdx].hp <= 0 {
                npcNode.removeFromParentNode()
                npcs.remove(at: nIdx)
            }
        }
    }

    private func triggerExplosion(at center: SCNVector3) {
        let flashGeo = SCNSphere(radius: 2.8)
        let flashMat = SCNMaterial()
        flashMat.diffuse.contents = UIColor.orange
        flashMat.emission.contents = UIColor.red
        flashMat.transparency = 0.75
        flashGeo.materials = [flashMat]

        let flash = SCNNode(geometry: flashGeo)
        flash.position = center
        scene.rootNode.addChildNode(flash)

        for p in props {
            let pPos = p.node.presentation.worldPosition
            let dist: Float = vecDist(center, pPos)
            if dist < 8.0 && dist > 0.01 {
                let rawDir = SCNVector3(pPos.x - center.x, pPos.y - center.y, pPos.z - center.z)
                let dir = vecNorm(rawDir)
                let bx: Float = dir.x * 22.0
                let bz: Float = dir.z * 22.0
                p.node.physicsBody?.applyForce(SCNVector3(bx, 10.0, bz), asImpulse: true)
            }
        }

        for i in stride(from: npcs.count - 1, through: 0, by: -1) {
            let nPos = npcs[i].node.presentation.worldPosition
            if vecDist(center, nPos) < 7.5 {
                npcs[i].node.removeFromParentNode()
                npcs.remove(at: i)
            }
        }

        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.25
        flash.scale = SCNVector3(1.8, 1.8, 1.8)
        flash.opacity = 0.0
        SCNTransaction.completionBlock = { flash.removeFromParentNode() }
        SCNTransaction.commit()
    }

    private func spawnCrateDebris(at center: SCNVector3) {
        let woodMat = SCNMaterial()
        woodMat.diffuse.contents = UIColor(red: 0.66, green: 0.43, blue: 0.20, alpha: 1.0)
        for _ in 0..<5 {
            let splinter = SCNNode(geometry: SCNBox(width: 0.25, height: 0.12, length: 0.55, chamferRadius: 0.01))
            splinter.geometry?.materials = [woodMat]
            let sx: Float = center.x + Float.random(in: -0.4...0.4)
            let sy: Float = center.y + Float.random(in: 0.2...0.8)
            let sz: Float = center.z + Float.random(in: -0.4...0.4)
            splinter.position = SCNVector3(sx, sy, sz)
            splinter.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
            let ix: Float = Float.random(in: -5.0...5.0)
            let iy: Float = Float.random(in: 3.0...7.0)
            let iz: Float = Float.random(in: -5.0...5.0)
            splinter.physicsBody?.applyForce(SCNVector3(ix, iy, iz), asImpulse: true)
            scene.rootNode.addChildNode(splinter)
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                splinter.removeFromParentNode()
            }
        }
    }

    private func updatePhysBeam(to targetPos: SCNVector3) {
        removePhysBeam()
        let start = weaponRoot.presentation.worldPosition
        let dx: Float = targetPos.x - start.x
        let dy: Float = targetPos.y - start.y
        let dz: Float = targetPos.z - start.z
        let len: Float = sqrt(dx * dx + dy * dy + dz * dz)
        guard len > 0.05 else { return }

        let beamGeo = SCNCylinder(radius: 0.025, height: CGFloat(len))
        let beamMat = SCNMaterial()
        beamMat.diffuse.contents = UIColor.cyan
        beamMat.emission.contents = UIColor(red: 0.1, green: 0.9, blue: 1.0, alpha: 1.0)
        beamGeo.materials = [beamMat]

        let beam = SCNNode(geometry: beamGeo)
        let midX: Float = (start.x + targetPos.x) * 0.5
        let midY: Float = (start.y + targetPos.y) * 0.5
        let midZ: Float = (start.z + targetPos.z) * 0.5
        beam.position = SCNVector3(midX, midY, midZ)

        let dirX: Float = dx / len
        let dirY: Float = dy / len
        let dirZ: Float = dz / len
        let ax: Float = -dirZ
        let ay: Float = 0
        let az: Float = dirX
        let clampedDot: Float = max(-1.0, min(1.0, dirY))
        let angle: Float = acos(clampedDot)
        let axLen: Float = sqrt(ax * ax + ay * ay + az * az)
        if axLen > 0.0001 {
            beam.rotation = SCNVector4(ax / axLen, ay / axLen, az / axLen, angle)
        }
        scene.rootNode.addChildNode(beam)
        physBeamNode = beam
    }

    private func removePhysBeam() {
        physBeamNode?.removeFromParentNode()
        physBeamNode = nil
    }

    // MARK: - Frame Loop
    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        let rawDt: TimeInterval = time - lastRenderTime
        lastRenderTime = time
        let clampedRaw: TimeInterval = min(max(rawDt, 1.0 / 120.0), 0.05)
        let dt = Float(clampedRaw)

        frameAccumulator += rawDt
        frameCounter += 1
        if frameAccumulator >= 0.35 {
            let ratio: Double = Double(frameCounter) / frameAccumulator
            let fps: Int = Int(round(ratio))
            frameAccumulator = 0
            frameCounter = 0
            let shownFps: Int = min(fps, fpsLock)
            DispatchQueue.main.async { [weak self] in
                self?.fpsLabel?.text = "FPS: \(shownFps)"
            }
        }

        if isPausedGame || isInMainMenu { return }

        DispatchQueue.main.async { [weak self] in
            self?.stepSimulation(dt: dt)
        }
    }

    private func stepSimulation(dt: Float) {
        let fX: Float = sin(yaw)
        let fZ: Float = -cos(yaw)
        let rX: Float = cos(yaw)
        let rZ: Float = sin(yaw)

        let speed: Float = 6.2
        let inX = Float(moveInput.x)
        let inY = Float(-moveInput.y)
        let moveX: Float = (fX * inY + rX * inX) * speed
        let moveZ: Float = (fZ * inY + rZ * inX) * speed

        let moveMag: Float = sqrt(moveX * moveX + moveZ * moveZ)
        if moveMag > 0.05 {
            walkBobPhase += dt * 11.0
        } else {
            walkBobPhase = 0
        }

        playerPos.x += moveX * dt
        playerPos.z += moveZ * dt
        playerPos.x = max(-42, min(42, playerPos.x))
        playerPos.z = max(-42, min(42, playerPos.z))

        let inPoolX: Bool = abs(playerPos.x + 8.0) < 3.6
        let inPoolZ: Bool = abs(playerPos.z - 2.0) < 5.6
        if inPoolX && inPoolZ {
            let targetY: Float = -2.2
            let blend: Float = min(1.0, dt * 6.0)
            playerPos.y += (targetY - playerPos.y) * blend
        } else {
            let blend: Float = min(1.0, dt * 10.0)
            playerPos.y += (playerEyeHeight - playerPos.y) * blend
        }

        let bobY: Float = sin(walkBobPhase) * 0.045
        cameraNode.position = SCNVector3(playerPos.x, playerPos.y + bobY, playerPos.z)
        cameraNode.eulerAngles = SCNVector3(pitch, -yaw, 0)

        weaponRecoil = max(0, weaponRecoil - dt * 6.5)
        weaponSwingProgress = max(0, weaponSwingProgress - dt * 5.0)

        let swingAngle: Float = -sin(weaponSwingProgress * Float.pi) * 0.85
        let recoilZ: Float = weaponRecoil * 0.11
        let halfBob: Float = walkBobPhase * 0.5
        let bobX: Float = cos(halfBob) * 0.015
        let bobWeaponY: Float = abs(sin(halfBob)) * 0.015

        let wx: Float = 0.34 + bobX
        let wy: Float = -0.32 - bobWeaponY
        let wz: Float = -0.62 + recoilZ
        weaponRoot.position = SCNVector3(wx, wy, wz)
        weaponRoot.eulerAngles = SCNVector3(swingAngle, 0, 0)

        if let held = heldPropNode {
            let camWorld = cameraNode.presentation.worldPosition
            let camFront = vecNorm(cameraNode.presentation.worldFront)
            let desiredX: Float = camWorld.x + camFront.x * heldDistance
            let desiredY: Float = camWorld.y + camFront.y * heldDistance
            let desiredZ: Float = camWorld.z + camFront.z * heldDistance

            let cur = held.presentation.worldPosition
            let factor: Float = min(1.0, dt * 16.0)
            let nextX: Float = cur.x + (desiredX - cur.x) * factor
            let nextY: Float = cur.y + (desiredY - cur.y) * factor
            let nextZ: Float = cur.z + (desiredZ - cur.z) * factor
            let nextPos = SCNVector3(nextX, nextY, nextZ)
            held.position = nextPos
            updatePhysBeam(to: nextPos)
        }

        for i in 0..<npcs.count {
            npcs[i].walkPhase += dt * 5.0
            let phase: Float = npcs[i].walkPhase
            if let lLeg = npcs[i].node.childNode(withName: "leftLeg", recursively: true),
               let rLeg = npcs[i].node.childNode(withName: "rightLeg", recursively: true) {
                lLeg.eulerAngles.x = sin(phase) * 0.55
                rLeg.eulerAngles.x = -sin(phase) * 0.55
            }

            if npcs[i].isZombie {
                let nPos = npcs[i].node.position
                let dx: Float = playerPos.x - nPos.x
                let dz: Float = playerPos.z - nPos.z
                let dist: Float = sqrt(dx * dx + dz * dz)
                if dist > 1.4 && dist < 24.0 {
                    let dirX: Float = dx / dist
                    let dirZ: Float = dz / dist
                    npcs[i].node.position.x += dirX * dt * 2.1
                    npcs[i].node.position.z += dirZ * dt * 2.1
                    npcs[i].node.eulerAngles.y = atan2(dirX, dirZ)
                }
            }
        }
    }

    // MARK: - HUD
    private func setupHUD() {
        hudContainer = UIView(frame: view.bounds)
        hudContainer.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        hudContainer.isHidden = true
        view.addSubview(hudContainer)

        fpsLabel = UILabel()
        fpsLabel.translatesAutoresizingMaskIntoConstraints = false
        fpsLabel.text = "FPS: \(fpsLock)"
        fpsLabel.textColor = UIColor(red: 0.25, green: 1.0, blue: 0.35, alpha: 1.0)
        fpsLabel.font = UIFont.monospacedSystemFont(ofSize: 15, weight: .bold)
        fpsLabel.backgroundColor = UIColor.black.withAlphaComponent(0.6)
        fpsLabel.layer.cornerRadius = 8
        fpsLabel.clipsToBounds = true
        fpsLabel.textAlignment = .center
        hudContainer.addSubview(fpsLabel)

        bigFireButton = UIButton(type: .system)
        bigFireButton.translatesAutoresizingMaskIntoConstraints = false
        bigFireButton.setTitle("FIRE / HIT", for: .normal)
        bigFireButton.setTitleColor(.white, for: .normal)
        bigFireButton.titleLabel?.font = UIFont.systemFont(ofSize: 16, weight: .heavy)
        bigFireButton.backgroundColor = UIColor.systemRed.withAlphaComponent(0.82)
        bigFireButton.layer.cornerRadius = 14
        bigFireButton.isHidden = true
        bigFireButton.addTarget(self, action: #selector(triggerPrimaryAction), for: .touchUpInside)
        hudContainer.addSubview(bigFireButton)

        pauseButton = UIButton(type: .system)
        pauseButton.translatesAutoresizingMaskIntoConstraints = false
        pauseButton.setTitle("II MENU", for: .normal)
        pauseButton.setTitleColor(.white, for: .normal)
        pauseButton.titleLabel?.font = UIFont.systemFont(ofSize: 14, weight: .bold)
        pauseButton.backgroundColor = UIColor.black.withAlphaComponent(0.65)
        pauseButton.layer.cornerRadius = 8
        pauseButton.addTarget(self, action: #selector(openPauseMenu), for: .touchUpInside)
        hudContainer.addSubview(pauseButton)

        spawnActionButton = UIButton(type: .system)
        spawnActionButton.translatesAutoresizingMaskIntoConstraints = false
        spawnActionButton.setTitle("SPAWN", for: .normal)
        spawnActionButton.setTitleColor(.white, for: .normal)
        spawnActionButton.titleLabel?.font = UIFont.systemFont(ofSize: 13, weight: .heavy)
        spawnActionButton.backgroundColor = UIColor.systemGreen.withAlphaComponent(0.85)
        spawnActionButton.layer.cornerRadius = 26
        spawnActionButton.addTarget(self, action: #selector(openSpawnMenu), for: .touchUpInside)
        hudContainer.addSubview(spawnActionButton)

        actionButton = UIButton(type: .system)
        actionButton.translatesAutoresizingMaskIntoConstraints = false
        actionButton.setTitle("USE", for: .normal)
        actionButton.setTitleColor(.white, for: .normal)
        actionButton.titleLabel?.font = UIFont.systemFont(ofSize: 15, weight: .heavy)
        actionButton.backgroundColor = UIColor.systemBlue.withAlphaComponent(0.85)
        actionButton.layer.cornerRadius = 30
        actionButton.addTarget(self, action: #selector(triggerPrimaryAction), for: .touchUpInside)
        hudContainer.addSubview(actionButton)

        // Floating joystick (appears where the user touches on the left side)
        stickBaseView = UIView()
        stickBaseView.translatesAutoresizingMaskIntoConstraints = false
        stickBaseView.backgroundColor = UIColor.white.withAlphaComponent(0.20)
        stickBaseView.layer.borderColor = UIColor.white.withAlphaComponent(0.55).cgColor
        stickBaseView.layer.borderWidth = 1.5
        stickBaseView.layer.cornerRadius = 46
        stickBaseView.isHidden = true
        hudContainer.addSubview(stickBaseView)

        stickKnobView = UIView()
        stickKnobView.translatesAutoresizingMaskIntoConstraints = false
        stickKnobView.backgroundColor = UIColor.white.withAlphaComponent(0.82)
        stickKnobView.layer.cornerRadius = 20
        stickBaseView.addSubview(stickKnobView)

        let slotsBar = UIStackView()
        slotsBar.translatesAutoresizingMaskIntoConstraints = false
        slotsBar.axis = .horizontal
        slotsBar.spacing = 4
        slotsBar.distribution = .fillEqually
        hudContainer.addSubview(slotsBar)

        for idx in 0..<6 {
            let btn = UIButton(type: .system)
            btn.tag = idx
            btn.titleLabel?.numberOfLines = 2
            btn.titleLabel?.textAlignment = .center
            btn.titleLabel?.font = UIFont.systemFont(ofSize: 9, weight: .bold)
            btn.layer.cornerRadius = 8
            btn.layer.borderWidth = 1.5
            btn.addTarget(self, action: #selector(selectSlot(_:)), for: .touchUpInside)
            slotsBar.addArrangedSubview(btn)
            slotButtons.append(btn)
        }

        plusButton = UIButton(type: .system)
        plusButton.translatesAutoresizingMaskIntoConstraints = false
        plusButton.setTitle("+", for: .normal)
        plusButton.setTitleColor(.white, for: .normal)
        plusButton.titleLabel?.font = UIFont.systemFont(ofSize: 22, weight: .bold)
        plusButton.backgroundColor = UIColor.systemGreen.withAlphaComponent(0.85)
        plusButton.layer.cornerRadius = 8
        plusButton.addTarget(self, action: #selector(openSpawnMenu), for: .touchUpInside)
        hudContainer.addSubview(plusButton)

        stickBaseLeftConstraint = stickBaseView.leadingAnchor.constraint(equalTo: hudContainer.leadingAnchor, constant: 20)
        stickBaseTopConstraint = stickBaseView.topAnchor.constraint(equalTo: hudContainer.topAnchor, constant: 120)

        NSLayoutConstraint.activate([
            fpsLabel.topAnchor.constraint(equalTo: hudContainer.safeAreaLayoutGuide.topAnchor, constant: 8),
            fpsLabel.leadingAnchor.constraint(equalTo: hudContainer.safeAreaLayoutGuide.leadingAnchor, constant: 12),
            fpsLabel.widthAnchor.constraint(equalToConstant: 86),
            fpsLabel.heightAnchor.constraint(equalToConstant: 30),

            bigFireButton.topAnchor.constraint(equalTo: hudContainer.safeAreaLayoutGuide.topAnchor, constant: 44),
            bigFireButton.leadingAnchor.constraint(equalTo: hudContainer.safeAreaLayoutGuide.leadingAnchor, constant: 12),
            bigFireButton.widthAnchor.constraint(equalToConstant: 124),
            bigFireButton.heightAnchor.constraint(equalToConstant: 64),

            pauseButton.topAnchor.constraint(equalTo: hudContainer.safeAreaLayoutGuide.topAnchor, constant: 8),
            pauseButton.trailingAnchor.constraint(equalTo: hudContainer.safeAreaLayoutGuide.trailingAnchor, constant: -12),
            pauseButton.widthAnchor.constraint(equalToConstant: 82),
            pauseButton.heightAnchor.constraint(equalToConstant: 30),

            stickBaseLeftConstraint,
            stickBaseTopConstraint,
            stickBaseView.widthAnchor.constraint(equalToConstant: 92),
            stickBaseView.heightAnchor.constraint(equalToConstant: 92),

            stickKnobView.centerXAnchor.constraint(equalTo: stickBaseView.centerXAnchor),
            stickKnobView.centerYAnchor.constraint(equalTo: stickBaseView.centerYAnchor),
            stickKnobView.widthAnchor.constraint(equalToConstant: 40),
            stickKnobView.heightAnchor.constraint(equalToConstant: 40),

            slotsBar.leadingAnchor.constraint(equalTo: hudContainer.safeAreaLayoutGuide.leadingAnchor, constant: 12),
            slotsBar.bottomAnchor.constraint(equalTo: hudContainer.safeAreaLayoutGuide.bottomAnchor, constant: -18),
            slotsBar.trailingAnchor.constraint(equalTo: plusButton.leadingAnchor, constant: -6),
            slotsBar.heightAnchor.constraint(equalToConstant: 44),

            plusButton.trailingAnchor.constraint(equalTo: spawnActionButton.leadingAnchor, constant: -8),
            plusButton.bottomAnchor.constraint(equalTo: hudContainer.safeAreaLayoutGuide.bottomAnchor, constant: -18),
            plusButton.widthAnchor.constraint(equalToConstant: 38),
            plusButton.heightAnchor.constraint(equalToConstant: 44),

            spawnActionButton.trailingAnchor.constraint(equalTo: actionButton.leadingAnchor, constant: -8),
            spawnActionButton.bottomAnchor.constraint(equalTo: hudContainer.safeAreaLayoutGuide.bottomAnchor, constant: -16),
            spawnActionButton.widthAnchor.constraint(equalToConstant: 66),
            spawnActionButton.heightAnchor.constraint(equalToConstant: 52),

            actionButton.trailingAnchor.constraint(equalTo: hudContainer.safeAreaLayoutGuide.trailingAnchor, constant: -12),
            actionButton.bottomAnchor.constraint(equalTo: hudContainer.safeAreaLayoutGuide.bottomAnchor, constant: -14),
            actionButton.widthAnchor.constraint(equalToConstant: 58),
            actionButton.heightAnchor.constraint(equalToConstant: 58)
        ])

        applyControlLayoutSettings()
        refreshSlotButtons()
    }

    private func applyControlLayoutSettings() {
        bigFireButton.isHidden = !bigTopLeftFireButton
        actionButton.isHidden = bigTopLeftFireButton
    }

    private func refreshSlotButtons() {
        for (i, btn) in slotButtons.enumerated() {
            let selected = (i == selectedSlot)
            btn.backgroundColor = selected ? UIColor.white.withAlphaComponent(0.32) : UIColor.black.withAlphaComponent(0.58)
            btn.layer.borderColor = selected ? UIColor.systemYellow.cgColor : UIColor.white.withAlphaComponent(0.25).cgColor
            if let item = slots[i] {
                btn.setTitle("\(item.badge)\n\(item.rawValue)", for: .normal)
                btn.setTitleColor(.white, for: .normal)
            } else {
                btn.setTitle("\(i + 1)\n-", for: .normal)
                btn.setTitleColor(.lightGray, for: .normal)
            }
        }
    }

    @objc private func selectSlot(_ sender: UIButton) {
        selectedSlot = sender.tag
        if slots[selectedSlot] == nil {
            slots[selectedSlot] = .cube
        }
        refreshSlotButtons()
        rebuildWeaponModel()
    }

    // MARK: - Floating Stick & Camera Look Gestures
    private func setupGestures() {
        let panLook = UIPanGestureRecognizer(target: self, action: #selector(handleLookPan(_:)))
        panLook.cancelsTouchesInView = false
        sceneView.addGestureRecognizer(panLook)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        guard !isPausedGame && !isInMainMenu else { return }

        for t in touches {
            let pt = t.location(in: hudContainer)
            let onLeftHalf = pt.x < hudContainer.bounds.width * 0.48
            let inBottomBar = pt.y > hudContainer.bounds.height - 86
            let inTopBar = pt.y < 116 && pt.x < 150

            if stickTouchId == nil && onLeftHalf && !inBottomBar && !inTopBar {
                stickTouchId = ObjectIdentifier(t)
                stickOrigin = pt
                stickBaseLeftConstraint.constant = pt.x - 46
                stickBaseTopConstraint.constant = pt.y - 46
                stickKnobView.transform = .identity
                stickBaseView.isHidden = false
                moveInput = .zero
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesMoved(touches, with: event)
        guard let activeId = stickTouchId, let origin = stickOrigin else { return }

        for t in touches where ObjectIdentifier(t) == activeId {
            let pt = t.location(in: hudContainer)
            let maxRadius: CGFloat = 28
            let dx = pt.x - origin.x
            let dy = pt.y - origin.y
            let dist = hypot(dx, dy)
            let clampedX = dist > maxRadius ? dx / dist * maxRadius : dx
            let clampedY = dist > maxRadius ? dy / dist * maxRadius : dy

            stickKnobView.transform = CGAffineTransform(translationX: clampedX, y: clampedY)
            moveInput = CGPoint(x: clampedX / maxRadius, y: clampedY / maxRadius)
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        guard let activeId = stickTouchId else { return }
        for t in touches where ObjectIdentifier(t) == activeId {
            releaseFloatingStick()
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)
        guard let activeId = stickTouchId else { return }
        for t in touches where ObjectIdentifier(t) == activeId {
            releaseFloatingStick()
        }
    }

    private func releaseFloatingStick() {
        stickTouchId = nil
        stickOrigin = nil
        stickBaseView.isHidden = true
        stickKnobView.transform = .identity
        moveInput = .zero
    }

    @objc private func handleLookPan(_ gesture: UIPanGestureRecognizer) {
        guard !isPausedGame && !isInMainMenu else { return }
        if stickTouchId != nil {
            let loc = gesture.location(in: hudContainer)
            if loc.x < hudContainer.bounds.width * 0.48 {
                return
            }
        }
        let delta = gesture.translation(in: view)
        yaw -= Float(delta.x) * 0.0055
        let maxPitch: Float = Float.pi / 2.2
        pitch = max(-maxPitch, min(maxPitch, pitch - Float(delta.y) * 0.0055))
        gesture.setTranslation(.zero, in: view)
    }

    // MARK: - Main Menu & Settings
    private func showMainMenu() {
        isInMainMenu = true
        isPausedGame = false
        hudContainer.isHidden = true
        releaseFloatingStick()
        mainMenuOverlay?.removeFromSuperview()

        let overlay = UIView(frame: view.bounds)
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        overlay.backgroundColor = UIColor(red: 0.08, green: 0.11, blue: 0.16, alpha: 0.90)

        let stack = UIStackView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.spacing = 14
        stack.alignment = .fill
        overlay.addSubview(stack)

        let titleLabel = UILabel()
        titleLabel.text = "Gmod"
        titleLabel.textColor = UIColor(red: 0.35, green: 0.78, blue: 1.0, alpha: 1.0)
        titleLabel.textAlignment = .center
        titleLabel.font = UIFont.systemFont(ofSize: 44, weight: .black)
        stack.addArrangedSubview(titleLabel)

        let playBtn = makeMenuButton(title: "Play", color: UIColor.systemGreen)
        playBtn.addTarget(self, action: #selector(startGameFromMenu), for: .touchUpInside)
        stack.addArrangedSubview(playBtn)

        let settingsBtn = makeMenuButton(title: "Settings", color: UIColor.systemBlue)
        settingsBtn.addTarget(self, action: #selector(openSettingsMenu), for: .touchUpInside)
        stack.addArrangedSubview(settingsBtn)

        let exitBtn = makeMenuButton(title: "Exit", color: UIColor.systemRed)
        exitBtn.addTarget(self, action: #selector(exitGameApp), for: .touchUpInside)
        stack.addArrangedSubview(exitBtn)

        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: overlay.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: overlay.centerYAnchor),
            stack.widthAnchor.constraint(equalToConstant: 250)
        ])

        view.addSubview(overlay)
        mainMenuOverlay = overlay
    }

    private func makeMenuButton(title: String, color: UIColor) -> UIButton {
        let btn = UIButton(type: .system)
        btn.setTitle(title, for: .normal)
        btn.setTitleColor(.white, for: .normal)
        btn.titleLabel?.font = UIFont.systemFont(ofSize: 17, weight: .bold)
        btn.backgroundColor = color
        btn.layer.cornerRadius = 10
        btn.heightAnchor.constraint(equalToConstant: 46).isActive = true
        return btn
    }

    @objc private func startGameFromMenu() {
        mainMenuOverlay?.removeFromSuperview()
        mainMenuOverlay = nil
        isInMainMenu = false
        isPausedGame = false
        hudContainer.isHidden = false
    }

    @objc private func openSettingsMenu() {
        settingsOverlay?.removeFromSuperview()

        let overlay = UIView(frame: view.bounds)
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        overlay.backgroundColor = UIColor.black.withAlphaComponent(0.84)

        let stack = UIStackView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.spacing = 12
        stack.alignment = .fill
        overlay.addSubview(stack)

        let heading = UILabel()
        heading.text = "Settings"
        heading.textColor = .white
        heading.textAlignment = .center
        heading.font = UIFont.boldSystemFont(ofSize: 22)
        stack.addArrangedSubview(heading)

        let controlsBtn = makeMenuButton(title: "Controls", color: UIColor.systemIndigo)
        controlsBtn.addTarget(self, action: #selector(openControlsSettings), for: .touchUpInside)
        stack.addArrangedSubview(controlsBtn)

        let fpsBtn = makeMenuButton(title: "FPS Lock: \(fpsLock)", color: UIColor.systemTeal)
        fpsBtn.tag = 901
        fpsBtn.addTarget(self, action: #selector(toggleFpsLock(_:)), for: .touchUpInside)
        stack.addArrangedSubview(fpsBtn)

        let backBtn = makeMenuButton(title: "Back", color: UIColor.darkGray)
        backBtn.addTarget(self, action: #selector(closeSettingsMenu), for: .touchUpInside)
        stack.addArrangedSubview(backBtn)

        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: overlay.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: overlay.centerYAnchor),
            stack.widthAnchor.constraint(equalToConstant: 260)
        ])

        view.addSubview(overlay)
        settingsOverlay = overlay
    }

    @objc private func toggleFpsLock(_ sender: UIButton) {
        fpsLock = (fpsLock == 60) ? 30 : 60
        sceneView.preferredFramesPerSecond = fpsLock
        fpsLabel.text = "FPS: \(fpsLock)"
        sender.setTitle("FPS Lock: \(fpsLock)", for: .normal)
    }

    @objc private func closeSettingsMenu() {
        settingsOverlay?.removeFromSuperview()
        settingsOverlay = nil
    }

    @objc private func openControlsSettings() {
        controlsSettingsOverlay?.removeFromSuperview()

        let overlay = UIView(frame: view.bounds)
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        overlay.backgroundColor = UIColor.black.withAlphaComponent(0.88)

        let stack = UIStackView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.spacing = 12
        stack.alignment = .fill
        overlay.addSubview(stack)

        let heading = UILabel()
        heading.text = "Controls"
        heading.textColor = .white
        heading.textAlignment = .center
        heading.font = UIFont.boldSystemFont(ofSize: 22)
        stack.addArrangedSubview(heading)

        let modeTitle = bigTopLeftFireButton ? "Fire / Hit Button: Big Top-Left" : "Fire / Hit Button: Standard Right"
        let fireSizeBtn = makeMenuButton(title: modeTitle, color: UIColor.systemOrange)
        fireSizeBtn.addTarget(self, action: #selector(toggleFireButtonMode(_:)), for: .touchUpInside)
        stack.addArrangedSubview(fireSizeBtn)

        let backBtn = makeMenuButton(title: "Back", color: UIColor.darkGray)
        backBtn.addTarget(self, action: #selector(closeControlsSettings), for: .touchUpInside)
        stack.addArrangedSubview(backBtn)

        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: overlay.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: overlay.centerYAnchor),
            stack.widthAnchor.constraint(equalToConstant: 290)
        ])

        view.addSubview(overlay)
        controlsSettingsOverlay = overlay
    }

    @objc private func toggleFireButtonMode(_ sender: UIButton) {
        bigTopLeftFireButton.toggle()
        applyControlLayoutSettings()
        sender.setTitle(
            bigTopLeftFireButton ? "Fire / Hit Button: Big Top-Left" : "Fire / Hit Button: Standard Right",
            for: .normal
        )
    }

    @objc private func closeControlsSettings() {
        controlsSettingsOverlay?.removeFromSuperview()
        controlsSettingsOverlay = nil
    }

    // MARK: - Spawn Menu & Pause Menu
    @objc private func openSpawnMenu() {
        guard spawnMenuOverlay == nil && !isInMainMenu else { return }
        isPausedGame = true
        releaseFloatingStick()
        menuItemToButtonMap.removeAll()

        let overlay = UIView(frame: view.bounds)
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        overlay.backgroundColor = UIColor.black.withAlphaComponent(0.75)

        let card = UIView()
        card.translatesAutoresizingMaskIntoConstraints = false
        card.backgroundColor = UIColor(red: 0.14, green: 0.15, blue: 0.19, alpha: 0.98)
        card.layer.cornerRadius = 14
        overlay.addSubview(card)

        let title = UILabel()
        title.translatesAutoresizingMaskIntoConstraints = false
        title.text = "Spawn Menu (Slot \(selectedSlot + 1))"
        title.textColor = .white
        title.font = UIFont.boldSystemFont(ofSize: 16)
        card.addSubview(title)

        let closeBtn = UIButton(type: .system)
        closeBtn.translatesAutoresizingMaskIntoConstraints = false
        closeBtn.setTitle("X", for: .normal)
        closeBtn.setTitleColor(.white, for: .normal)
        closeBtn.titleLabel?.font = UIFont.boldSystemFont(ofSize: 18)
        closeBtn.addTarget(self, action: #selector(closeSpawnMenu), for: .touchUpInside)
        card.addSubview(closeBtn)

        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(scroll)

        let stack = UIStackView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.spacing = 8
        scroll.addSubview(stack)

        for (index, item) in SpawnItem.allCases.enumerated() {
            menuItemToButtonMap[index] = item
            let b = UIButton(type: .system)
            b.tag = index
            b.setTitle("[\(item.badge)] \(item.rawValue)", for: .normal)
            b.setTitleColor(.white, for: .normal)
            b.titleLabel?.font = UIFont.systemFont(ofSize: 14, weight: .semibold)
            b.backgroundColor = UIColor.white.withAlphaComponent(0.12)
            b.layer.cornerRadius = 8
            b.heightAnchor.constraint(equalToConstant: 38).isActive = true
            b.addTarget(self, action: #selector(handleSpawnOptionTap(_:)), for: .touchUpInside)
            stack.addArrangedSubview(b)
        }

        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: overlay.centerXAnchor),
            card.centerYAnchor.constraint(equalTo: overlay.centerYAnchor),
            card.widthAnchor.constraint(equalTo: overlay.widthAnchor, multiplier: 0.84),
            card.heightAnchor.constraint(equalTo: overlay.heightAnchor, multiplier: 0.78),

            title.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
            title.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),

            closeBtn.centerYAnchor.constraint(equalTo: title.centerYAnchor),
            closeBtn.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),

            scroll.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 10),
            scroll.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            scroll.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            scroll.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14),

            stack.topAnchor.constraint(equalTo: scroll.topAnchor),
            stack.leadingAnchor.constraint(equalTo: scroll.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: scroll.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: scroll.bottomAnchor),
            stack.widthAnchor.constraint(equalTo: scroll.widthAnchor)
        ])

        view.addSubview(overlay)
        spawnMenuOverlay = overlay
    }

    @objc private func handleSpawnOptionTap(_ sender: UIButton) {
        guard let item = menuItemToButtonMap[sender.tag] else { return }
        if item.isWeapon {
            slots[selectedSlot] = item
            refreshSlotButtons()
            rebuildWeaponModel()
        } else {
            let forward = vecNorm(cameraNode.presentation.worldFront)
            let sx: Float = playerPos.x + forward.x * 3.5
            let sy: Float = max(0.8, playerPos.y + forward.y * 2.5)
            let sz: Float = playerPos.z + forward.z * 3.5
            let spawnPos = SCNVector3(sx, sy, sz)
            spawnEntity(item, at: spawnPos)
        }
        closeSpawnMenu()
    }

    @objc private func closeSpawnMenu() {
        spawnMenuOverlay?.removeFromSuperview()
        spawnMenuOverlay = nil
        isPausedGame = false
    }

    @objc private func openPauseMenu() {
        guard pauseMenuOverlay == nil && !isInMainMenu else { return }
        isPausedGame = true
        releaseFloatingStick()

        let overlay = UIView(frame: view.bounds)
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        overlay.backgroundColor = UIColor.black.withAlphaComponent(0.78)

        let box = UIStackView()
        box.translatesAutoresizingMaskIntoConstraints = false
        box.axis = .vertical
        box.spacing = 12
        box.alignment = .fill
        overlay.addSubview(box)

        let heading = UILabel()
        heading.text = "PAUSED"
        heading.textColor = .white
        heading.textAlignment = .center
        heading.font = UIFont.boldSystemFont(ofSize: 22)
        box.addArrangedSubview(heading)

        let resumeBtn = makeMenuButton(title: "Resume", color: UIColor.systemGreen)
        resumeBtn.addTarget(self, action: #selector(closePauseMenu), for: .touchUpInside)
        box.addArrangedSubview(resumeBtn)

        let settingsBtn = makeMenuButton(title: "Settings", color: UIColor.systemBlue)
        settingsBtn.addTarget(self, action: #selector(openSettingsMenu), for: .touchUpInside)
        box.addArrangedSubview(settingsBtn)

        let mainMenuBtn = makeMenuButton(title: "Main Menu", color: UIColor.systemPurple)
        mainMenuBtn.addTarget(self, action: #selector(returnToMainMenuFromPause), for: .touchUpInside)
        box.addArrangedSubview(mainMenuBtn)

        let exitBtn = makeMenuButton(title: "Exit Game", color: UIColor.systemRed)
        exitBtn.addTarget(self, action: #selector(exitGameApp), for: .touchUpInside)
        box.addArrangedSubview(exitBtn)

        NSLayoutConstraint.activate([
            box.centerXAnchor.constraint(equalTo: overlay.centerXAnchor),
            box.centerYAnchor.constraint(equalTo: overlay.centerYAnchor),
            box.widthAnchor.constraint(equalToConstant: 240)
        ])

        view.addSubview(overlay)
        pauseMenuOverlay = overlay
    }

    @objc private func closePauseMenu() {
        pauseMenuOverlay?.removeFromSuperview()
        pauseMenuOverlay = nil
        isPausedGame = false
    }

    @objc private func returnToMainMenuFromPause() {
        closePauseMenu()
        showMainMenu()
    }

    @objc private func exitGameApp() {
        exit(0)
    }
}
