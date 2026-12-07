import UIKit
import SceneKit

final class GameViewController: UIViewController, SCNSceneRendererDelegate {

    // MARK: - Types
    private enum MapId: String, CaseIterable {
        case construct = "gm_construct"
        case flatgrass = "gm_flatgrass"
    }

    private enum SpawnItem: String, CaseIterable {
        // Classic GMod Props
        case blueBarrel = "Blue Oil Drum"
        case explosiveBarrel = "Explosive Barrel"
        case woodPallet = "Wood Pallet"
        case concreteBarrier = "Concrete Barrier"
        case carTire = "Car Tire"
        case bathtub = "Bathtub"
        case watermelon = "Watermelon"
        case trafficCone = "Traffic Cone"
        case couch = "Old Couch"
        case supplyCrate = "HL2 Supply Crate"
        case metalContainer = "Cargo Container"

        // NPCs
        case citizen = "Citizen"
        case zombie = "Zombie"
        case fastZombie = "Fast Zombie"
        case combineSoldier = "Combine Soldier"

        // Full GMod / HL2 Arsenal
        case physgun = "Physgun"
        case gravgun = "Gravity Gun"
        case toolgun = "Tool Gun"
        case crowbar = "Crowbar"
        case stunstick = "Stunstick"
        case pistol = "9mm Pistol"
        case revolver = ".357 Magnum"
        case smg = "SMG1"
        case ar2 = "AR2 Pulse Rifle"
        case shotgun = "SPAS-12 Shotgun"
        case crossbow = "Crossbow"
        case rpg = "RPG Launcher"

        var isWeapon: Bool {
            switch self {
            case .physgun, .gravgun, .toolgun, .crowbar, .stunstick, .pistol, .revolver, .smg, .ar2, .shotgun, .crossbow, .rpg:
                return true
            default:
                return false
            }
        }

        var isNpc: Bool {
            switch self {
            case .citizen, .zombie, .fastZombie, .combineSoldier:
                return true
            default:
                return false
            }
        }

        var magSize: Int {
            switch self {
            case .pistol: return 18
            case .revolver: return 6
            case .smg: return 45
            case .ar2: return 30
            case .shotgun: return 6
            case .crossbow: return 1
            case .rpg: return 1
            default: return 0
            }
        }

        var fireRate: Float {
            switch self {
            case .smg: return 0.08
            case .ar2: return 0.11
            case .pistol: return 0.18
            case .revolver: return 0.45
            case .shotgun: return 0.65
            case .crossbow: return 0.9
            case .rpg: return 1.1
            case .crowbar, .stunstick: return 0.38
            default: return 0.15
            }
        }
    }

    private struct NpcData {
        let node: SCNNode
        var hp: Float
        let isHostile: Bool
        let speed: Float
        var frozen: Bool = false
    }

    private struct PropData {
        let node: SCNNode
        let kind: SpawnItem
        var hp: Float
        var frozen: Bool = false
    }

    private struct Projectile {
        let node: SCNNode
        let vel: SCNVector3
        var life: Float
        let damage: Float
        let isExplosive: Bool
    }

    // MARK: - Scene & Player
    private var sceneView: SCNView!
    private var scene: SCNScene!
    private var worldRoot: SCNNode!
    private var cameraNode: SCNNode!
    private var weaponRoot: SCNNode!
    private var weaponMeshGroup: SCNNode!
    private var muzzleFlashNode: SCNNode!
    private var physBeamNode: SCNNode?

    private var currentMap: MapId = .construct
    private var playerPos = SCNVector3(0, 1.8, 16)
    private var playerVel = SCNVector3Zero
    private var isGrounded = true
    private var jumpQueued = false
    private var yaw: Float = 0
    private var pitch: Float = -0.04
    private let eyeHeight: Float = 1.75

    // Movement & Bhop
    private var moveInput = CGPoint.zero
    private let baseWalkSpeed: Float = 7.2
    private let maxBhopSpeed: Float = 19.5

    // Multi-touch
    private weak var stickTouch: UITouch?
    private weak var lookTouch: UITouch?
    private var stickOrigin: CGPoint?
    private var lastLookPoint: CGPoint?

    // Weapons & State
    private var allWeapons: [SpawnItem] = [.physgun, .gravgun, .toolgun, .crowbar, .stunstick, .pistol, .revolver, .smg, .ar2, .shotgun, .crossbow, .rpg]
    private var currentWeaponIndex = 0
    private var ammoMap: [SpawnItem: Int] = [
        .pistol: 18, .revolver: 6, .smg: 45, .ar2: 30, .shotgun: 6, .crossbow: 1, .rpg: 1
    ]
    private var fireCooldown: Float = 0
    private var reloadTimer: Float = 0
    private var weaponRecoil: Float = 0
    private var swingProgress: Float = 0
    private var walkBobPhase: Float = 0
    private var isFiringHeld = false

    private var heldNode: SCNNode?
    private var heldDistance: Float = 4.5
    private var lastSpawnItem: SpawnItem = .blueBarrel

    // Entities
    private var npcs: [NpcData] = []
    private var props: [PropData] = []
    private var projectiles: [Projectile] = []
    private var lastTime: TimeInterval = 0

    // HUD
    private var hudView: UIView!
    private var stickBase: UIView!
    private var stickKnob: UIView!
    private var weaponLabel: UILabel!
    private var ammoLabel: UILabel!
    private var speedLabel: UILabel!
    private var spawnOverlay: UIView?

    private var currentWeapon: SpawnItem { allWeapons[currentWeaponIndex] }

    // MARK: - Lifecycle
    override func viewDidLoad() {
        super.viewDidLoad()
        setupScene()
        setupCameraAndWeapon()
        loadMap(.construct)
        setupHUD()
        lastTime = CACurrentMediaTime()
    }

    override var prefersStatusBarHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }

    // MARK: - Scene Setup (Optimized for iPhone 7 Plus)
    private func setupScene() {
        sceneView = SCNView(frame: view.bounds)
        sceneView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        sceneView.backgroundColor = UIColor(red: 0.48, green: 0.72, blue: 0.94, alpha: 1)
        sceneView.preferredFramesPerSecond = 60
        sceneView.antialiasingMode = .none // Smooth 60 FPS on A10 GPU
        sceneView.rendersContinuously = true
        sceneView.delegate = self
        sceneView.isMultipleTouchEnabled = true
        view.addSubview(sceneView)

        scene = SCNScene()
        scene.physicsWorld.gravity = SCNVector3(0, -16.5, 0)
        scene.fogStartDistance = 45
        scene.fogEndDistance = 140
        scene.fogColor = UIColor(red: 0.65, green: 0.82, blue: 0.95, alpha: 1)
        sceneView.scene = scene

        worldRoot = SCNNode()
        scene.rootNode.addChildNode(worldRoot)

        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 750
        scene.rootNode.addChildNode(ambient)

        let sun = SCNNode()
        sun.light = SCNLight()
        sun.light?.type = .directional
        sun.light?.intensity = 1400
        sun.light?.castsShadow = true
        sun.light?.shadowMapSize = CGSize(width: 1024, height: 1024)
        sun.eulerAngles = SCNVector3(-Float.pi / 3, Float.pi / 4, 0)
        scene.rootNode.addChildNode(sun)
    }

    private func setupCameraAndWeapon() {
        cameraNode = SCNNode()
        let cam = SCNCamera()
        cam.zNear = 0.05
        cam.zFar = 250
        cam.fieldOfView = 78
        cameraNode.camera = cam
        scene.rootNode.addChildNode(cameraNode)
        sceneView.pointOfView = cameraNode

        weaponRoot = SCNNode()
        weaponRoot.position = SCNVector3(0.30, -0.28, -0.55)
        cameraNode.addChildNode(weaponRoot)

        weaponMeshGroup = SCNNode()
        weaponRoot.addChildNode(weaponMeshGroup)

        let flashGeo = SCNSphere(radius: 0.08)
        let flashMat = SCNMaterial()
        flashMat.diffuse.contents = UIColor.yellow
        flashMat.emission.contents = UIColor.orange
        flashGeo.materials = [flashMat]
        muzzleFlashNode = SCNNode(geometry: flashGeo)
        muzzleFlashNode.position = SCNVector3(0, 0.04, -0.45)
        muzzleFlashNode.isHidden = true
        weaponRoot.addChildNode(muzzleFlashNode)

        rebuildWeaponModel()
    }

    // MARK: - Maps
    private func loadMap(_ map: MapId) {
        currentMap = map
        worldRoot.childNodes.forEach { $0.removeFromParentNode() }
        npcs.removeAll()
        props.removeAll()
        projectiles.removeAll()
        releaseHeldObject()

        playerPos = SCNVector3(0, 1.8, 16)
        playerVel = SCNVector3Zero

        let groundMat = SCNMaterial()
        groundMat.diffuse.contents = UIColor(red: 0.25, green: 0.54, blue: 0.18, alpha: 1)
        let ground = SCNNode(geometry: SCNBox(width: 160, height: 2, length: 160, chamferRadius: 0))
        ground.position = SCNVector3(0, -1, 0)
        ground.geometry?.materials = [groundMat]
        ground.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
        worldRoot.addChildNode(ground)

        if map == .construct {
            // Iconic gm_construct concrete plaza & towers
            let concMat = SCNMaterial()
            concMat.diffuse.contents = UIColor(white: 0.72, alpha: 1)
            let plaza = SCNNode(geometry: SCNBox(width: 46, height: 0.1, length: 46, chamferRadius: 0))
            plaza.position = SCNVector3(0, 0.02, 0)
            plaza.geometry?.materials = [concMat]
            worldRoot.addChildNode(plaza)

            let brickMat = SCNMaterial()
            brickMat.diffuse.contents = UIColor(red: 0.56, green: 0.22, blue: 0.16, alpha: 1)
            let darkRoom = SCNNode(geometry: SCNBox(width: 12, height: 4.5, length: 8, chamferRadius: 0.05))
            darkRoom.position = SCNVector3(14, 2.25, -8)
            darkRoom.geometry?.materials = [brickMat]
            darkRoom.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
          worldRoot.addChildNode(darkRoom)
let towerMat = SCNMaterial()
towerMat.diffuse.contents = UIColor(white: 0.85, alpha: 1)
let tower = SCNNode(geometry: SCNBox(width: 10, height: 22, length: 10, chamferRadius: 0.1))
tower.position = SCNVector3(-15, 11, -14)
tower.geometry?.materials = [towerMat]
tower.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
worldRoot.addChildNode(tower)
}
// Initial GMod props
spawnEntity(.blueBarrel, at: SCNVector3(-2, 0.8, 8))
spawnEntity(.explosiveBarrel, at: SCNVector3(2, 0.8, 8))
spawnEntity(.bathtub, at: SCNVector3(0, 0.6, 5))
spawnEntity(.watermelon, at: SCNVector3(0, 1.3, 5))
spawnEntity(.zombie, at: SCNVector3(6, 0.1, 2))
}
// MARK: - Realistic Weapon Models
private func rebuildWeaponModel() {
weaponMeshGroup.childNodes.forEach { $0.removeFromParentNode() }
let pitch90 = Float.pi * 0.5
// HEV Suit / Player Forearm & Glove
let suitMat = SCNMaterial()
suitMat.diffuse.contents = UIColor(red: 0.85, green: 0.42, blue: 0.08, alpha: 1)
let gloveMat = SCNMaterial()
gloveMat.diffuse.contents = UIColor(white: 0.15, alpha: 1)
let arm = SCNNode(geometry: SCNCylinder(radius: 0.038, height: 0.28))
arm.eulerAngles = SCNVector3(pitch90 - 0.15, 0.22, 0)
arm.position = SCNVector3(0.08, -0.09, 0.16)
arm.geometry?.materials = [suitMat]
weaponMeshGroup.addChildNode(arm)
let hand = SCNNode(geometry: SCNBox(width: 0.075, height: 0.07, length: 0.10, chamferRadius: 0.02))
hand.position = SCNVector3(0.02, -0.05, 0.02)
hand.geometry?.materials = [gloveMat]
weaponMeshGroup.addChildNode(hand)
let steel = metalMat(white: 0.28, metal: 0.85)
let chrome = metalMat(white: 0.78, metal: 0.9)
let wood = SCNMaterial(); wood.diffuse.contents = UIColor(red: 0.45, green: 0.23, blue: 0.10, alpha: 1)
switch currentWeapon {
case .physgun, .gravgun:
let isPhys = (currentWeapon == .physgun)
let coreMat = SCNMaterial()
let glowColor = isPhys ? UIColor.cyan : UIColor.orange
coreMat.diffuse.contents = glowColor
coreMat.emission.contents = glowColor
let body = SCNNode(geometry: SCNBox(width: 0.12, height: 0.13, length: 0.24, chamferRadius: 0.02))
body.geometry?.materials = [isPhys ? metalMat(white: 0.35, metal: 0.6) : wood]
weaponMeshGroup.addChildNode(body)
let core = SCNNode(geometry: SCNCylinder(radius: 0.045, height: 0.22))
core.eulerAngles = SCNVector3(pitch90, 0, 0)
core.position = SCNVector3(0, 0.01, -0.15)
core.geometry?.materials = [coreMat]
weaponMeshGroup.addChildNode(core)
for (px, py) in [(Float(0), Float(0.08)), (-0.07, -0.05), (0.07, -0.05)] {
let claw = SCNNode(geometry: SCNBox(width: 0.018, height: 0.018, length: 0.18, chamferRadius: 0.004))
claw.position = SCNVector3(px, py, -0.32)
claw.geometry?.materials = [steel]
weaponMeshGroup.addChildNode(claw)
}
case .toolgun:
let blueBody = SCNMaterial(); blueBody.diffuse.contents = UIColor(red: 0.15, green: 0.45, blue: 0.85, alpha: 1)
let screenMat = SCNMaterial(); screenMat.diffuse.contents = UIColor.green; screenMat.emission.contents = UIColor.green
let frame = SCNNode(geometry: SCNBox(width: 0.06, height: 0.08, length: 0.24, chamferRadius: 0.01))
frame.position = SCNVector3(0, 0.03, -0.1)
frame.geometry?.materials = [blueBody]
weaponMeshGroup.addChildNode(frame)
let screen = SCNNode(geometry: SCNBox(width: 0.05, height: 0.035, length: 0.01, chamferRadius: 0.002))
screen.position = SCNVector3(0, 0.08, -0.02)
screen.eulerAngles = SCNVector3(-0.3, 0, 0)
screen.geometry?.materials = [screenMat]
weaponMeshGroup.addChildNode(screen)
let emitter = SCNNode(geometry: SCNCylinder(radius: 0.022, height: 0.12))
emitter.eulerAngles = SCNVector3(pitch90, 0, 0)
emitter.position = SCNVector3(0, 0.03, -0.26)
emitter.geometry?.materials = [chrome]
weaponMeshGroup.addChildNode(emitter)
case .crowbar:
let redMat = SCNMaterial(); redMat.diffuse.contents = UIColor(red: 0.72, green: 0.10, blue: 0.10, alpha: 1)
let shaft = SCNNode(geometry: SCNCylinder(radius: 0.016, height: 0.48))
shaft.eulerAngles = SCNVector3(pitch90 - 0.12, 0, 0)
shaft.position = SCNVector3(0, 0, -0.15)
shaft.geometry?.materials = [redMat]
weaponMeshGroup.addChildNode(shaft)
let hook = SCNNode(geometry: SCNTorus(ringRadius: 0.045, pipeRadius: 0.015))
hook.eulerAngles = SCNVector3(0, pitch90, 0)
hook.position = SCNVector3(0, 0.04, -0.38)
hook.geometry?.materials = [chrome]
weaponMeshGroup.addChildNode(hook)
case .stunstick:
let glowMat = SCNMaterial(); glowMat.diffuse.contents = UIColor.cyan; glowMat.emission.contents = UIColor.cyan
let baton = SCNNode(geometry: SCNCylinder(radius: 0.022, height: 0.52))
baton.eulerAngles = SCNVector3(pitch90 - 0.1, 0, 0)
baton.position = SCNVector3(0, 0, -0.16)
baton.geometry?.materials = [steel]
weaponMeshGroup.addChildNode(baton)
let tip = SCNNode(geometry: SCNCylinder(radius: 0.026, height: 0.14))
tip.eulerAngles = SCNVector3(pitch90 - 0.1, 0, 0)
tip.position = SCNVector3(0, 0.035, -0.38)
tip.geometry?.materials = [glowMat]
weaponMeshGroup.addChildNode(tip)
case .pistol:
let slide = SCNNode(geometry: SCNBox(width: 0.048, height: 0.055, length: 0.23, chamferRadius: 0.01))
slide.position = SCNVector3(0, 0.03, -0.10)
slide.geometry?.materials = [steel]
weaponMeshGroup.addChildNode(slide)
let grip = SCNNode(geometry: SCNBox(width: 0.044, height: 0.13, length: 0.065, chamferRadius: 0.01))
grip.position = SCNVector3(0, -0.04, 0)
grip.eulerAngles = SCNVector3(-0.22, 0, 0)
grip.geometry?.materials = [gloveMat]
weaponMeshGroup.addChildNode(grip)
case .revolver:
let barrel = SCNNode(geometry: SCNCylinder(radius: 0.022, height: 0.28))
barrel.eulerAngles = SCNVector3(pitch90, 0, 0)
barrel.position = SCNVector3(0, 0.045, -0.16)
barrel.geometry?.materials = [chrome]
weaponMeshGroup.addChildNode(barrel)
let drum = SCNNode(geometry: SCNCylinder(radius: 0.038, height: 0.08))
drum.eulerAngles = SCNVector3(pitch90, 0, 0)
drum.position = SCNVector3(0, 0.03, -0.04)
drum.geometry?.materials = [chrome]
weaponMeshGroup.addChildNode(drum)
let grip = SCNNode(geometry: SCNBox(width: 0.045, height: 0.13, length: 0.065, chamferRadius: 0.015))
grip.position = SCNVector3(0, -0.04, 0.02)
grip.eulerAngles = SCNVector3(-0.3, 0, 0)
grip.geometry?.materials = [wood]
weaponMeshGroup.addChildNode(grip)
case .smg:
let body = SCNNode(geometry: SCNBox(width: 0.065, height: 0.09, length: 0.34, chamferRadius: 0.012))
body.position = SCNVector3(0, 0.02, -0.14)
body.geometry?.materials = [steel]
weaponMeshGroup.addChildNode(body)
let mag = SCNNode(geometry: SCNBox(width: 0.032, height: 0.16, length: 0.055, chamferRadius: 0.005))
mag.position = SCNVector3(0, -0.08, -0.16)
mag.eulerAngles = SCNVector3(0.18, 0, 0)
mag.geometry?.materials = [gloveMat]
weaponMeshGroup.addChildNode(mag)
case .ar2:
let pulseMat = SCNMaterial(); pulseMat.diffuse.contents = UIColor.systemBlue; pulseMat.emission.contents = UIColor.cyan
let body = SCNNode(geometry: SCNBox(width: 0.08, height: 0.11, length: 0.48, chamferRadius: 0.015))
body.position = SCNVector3(0, 0.02, -0.18)
body.geometry?.materials = [metalMat(white: 0.22, metal: 0.9)]
weaponMeshGroup.addChildNode(body)
let core = SCNNode(geometry: SCNCylinder(radius: 0.025, height: 0.18))
core.eulerAngles = SCNVector3(pitch90, 0, 0)
core.position = SCNVector3(0, 0.04, -0.24)
core.geometry?.materials = [pulseMat]
weaponMeshGroup.addChildNode(core)
case .shotgun:
let barrel = SCNNode(geometry: SCNCylinder(radius: 0.022, height: 0.56))
barrel.eulerAngles = SCNVector3(pitch90, 0, 0)
barrel.position = SCNVector3(0, 0.04, -0.24)
barrel.geometry?.materials = [steel]
weaponMeshGroup.addChildNode(barrel)
let pump = SCNNode(geometry: SCNCylinder(radius: 0.036, height: 0.18))
pump.eulerAngles = SCNVector3(pitch90, 0, 0)
pump.position = SCNVector3(0, 0.015, -0.26)
pump.geometry?.materials = [gloveMat]
weaponMeshGroup.addChildNode(pump)
case .crossbow:
let rebarMat = SCNMaterial(); rebarMat.diffuse.contents = UIColor.orange; rebarMat.emission.contents = UIColor.red
let stock = SCNNode(geometry: SCNBox(width: 0.06, height: 0.08, length: 0.55, chamferRadius: 0.01))
stock.position = SCNVector3(0, 0.01, -0.18)
stock.geometry?.materials = [wood]
weaponMeshGroup.addChildNode(stock)
let bow = SCNNode(geometry: SCNBox(width: 0.52, height: 0.02, length: 0.04, chamferRadius: 0.005))
bow.position = SCNVector3(0, 0.04, -0.42)
bow.geometry?.materials = [steel]
weaponMeshGroup.addChildNode(bow)
let bolt = SCNNode(geometry: SCNCylinder(radius: 0.008, height: 0.45))
bolt.eulerAngles = SCNVector3(pitch90, 0, 0)
bolt.position = SCNVector3(0, 0.055, -0.24)
bolt.geometry?.materials = [rebarMat]
weaponMeshGroup.addChildNode(bolt)
case .rpg:
let olive = SCNMaterial(); olive.diffuse.contents = UIColor(red: 0.24, green: 0.30, blue: 0.18, alpha: 1)
let tube = SCNNode(geometry: SCNCylinder(radius: 0.055, height: 0.72))
tube.eulerAngles = SCNVector3(pitch90, 0, 0)
tube.position = SCNVector3(0.02, 0.06, -0.20)
tube.geometry?.materials = [olive]
weaponMeshGroup.addChildNode(tube)
let laser = SCNNode(geometry: SCNBox(width: 0.03, height: 0.03, length: 0.08, chamferRadius: 0.005))
laser.position = SCNVector3(-0.05, 0.08, -0.35)
laser.geometry?.materials = [steel]
weaponMeshGroup.addChildNode(laser)
default: break
}
updateHUDLabels()
}
private func metalMat(white: CGFloat, metal: CGFloat) -> SCNMaterial {
let m = SCNMaterial()
m.diffuse.contents = UIColor(white: white, alpha: 1)
m.metalness.contents = metal
m.roughness.contents = 0.28
return m
}
// MARK: - Spawning GMod Props & NPCs
private func spawnEntity(_ item: SpawnItem, at pos: SCNVector3) {
if item.isWeapon {
if let idx = allWeapons.firstIndex(of: item) {
currentWeaponIndex = idx
rebuildWeaponModel()
}
return
}
if item.isNpc {
let npc = buildNpcNode(item)
npc.position = SCNVector3(pos.x, max(0.1, pos.y), pos.z)
let body = SCNPhysicsBody(type: .dynamic, shape: SCNPhysicsShape(geometry: SCNBox(width: 0.65, height: 1.9, length: 0.65, chamferRadius: 0.1), options: nil))
body.mass = 2.0
body.angularVelocityFactor = SCNVector3(0, 0.2, 0)
npc.physicsBody = body
worldRoot.addChildNode(npc)
npcs.append(NpcData(node: npc, hp: item == .combineSoldier ? 100 : 75, isHostile: item != .citizen, speed: item == .fastZombie ? 4.5 : 2.3))
return
}
let node = SCNNode()
node.position = pos
node.name = "prop"
var hp: Float = 60
var mass: CGFloat = 2.0
switch item {
case .blueBarrel:
let geo = SCNCylinder(radius: 0.45, height: 1.25)
geo.materials = [colorMat(UIColor(red: 0.10, green: 0.36, blue: 0.78, alpha: 1), metal: 0.5)]
node.geometry = geo
node.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
case .explosiveBarrel:
let geo = SCNCylinder(radius: 0.45, height: 1.25)
geo.materials = [colorMat(.systemRed, metal: 0.5)]
node.geometry = geo
node.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
hp = 20
case .woodPallet:
let geo = SCNBox(width: 1.8, height: 0.18, length: 1.4, chamferRadius: 0.02)
geo.materials = [colorMat(UIColor(red: 0.62, green: 0.42, blue: 0.20, alpha: 1))]
node.geometry = geo
node.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
mass = 1.6
case .concreteBarrier:
let geo = SCNBox(width: 2.2, height: 0.95, length: 0.55, chamferRadius: 0.05)
geo.materials = [colorMat(UIColor(white: 0.66, alpha: 1))]
node.geometry = geo
node.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
hp = 200; mass = 6.0
case .carTire:
let geo = SCNTorus(ringRadius: 0.42, pipeRadius: 0.16)
geo.materials = [colorMat(UIColor(white: 0.14, alpha: 1))]
node.geometry = geo
node.eulerAngles = SCNVector3(Float.pi * 0.5, 0, 0)
node.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
node.physicsBody?.restitution = 0.7
mass = 1.4
case .bathtub:
let tub = SCNNode(geometry: SCNBox(width: 1.75, height: 0.58, length: 0.85, chamferRadius: 0.12))
tub.geometry?.materials = [colorMat(UIColor(white: 0.94, alpha: 1))]
node.addChildNode(tub)
node.physicsBody = SCNPhysicsBody(type: .dynamic, shape: SCNPhysicsShape(node: node, options: nil))
mass = 4.2
case .watermelon:
let geo = SCNSphere(radius: 0.28)
geo.materials = [colorMat(UIColor(red: 0.18, green: 0.56, blue: 0.16, alpha: 1))]
node.geometry = geo
node.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
hp = 5; mass = 0.8
case .trafficCone:
let geo = SCNCone(topRadius: 0.06, bottomRadius: 0.28, height: 0.75)
geo.materials = [colorMat(.systemOrange)]
node.geometry = geo
node.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
mass = 0.6
case .couch:
let mat = colorMat(UIColor(red: 0.45, green: 0.25, blue: 0.18, alpha: 1))
let seat = SCNNode(geometry: SCNBox(width: 2.1, height: 0.42, length: 0.85, chamferRadius: 0.06))
seat.geometry?.materials = [mat]
let back = SCNNode(geometry: SCNBox(width: 2.1, height: 0.55, length: 0.22, chamferRadius: 0.06))
back.position = SCNVector3(0, 0.42, -0.32)
back.geometry?.materials = [mat]
node.addChildNode(seat); node.addChildNode(back)
node.physicsBody = SCNPhysicsBody(type: .dynamic, shape: SCNPhysicsShape(node: node, options: nil))
mass = 4.5
case .supplyCrate:
let geo = SCNBox(width: 1.0, height: 1.0, length: 1.0, chamferRadius: 0.03)
geo.materials = [colorMat(UIColor(red: 0.55, green: 0.46, blue: 0.24, alpha: 1))]
node.geometry = geo
node.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
hp = 25; mass = 1.5
case .metalContainer:
let geo = SCNBox(width: 2.8, height: 1.5, length: 1.4, chamferRadius: 0.03)
geo.materials = [colorMat(UIColor(red: 0.20, green: 0.40, blue: 0.62, alpha: 1), metal: 0.6)]
node.geometry = geo
node.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
hp = 160; mass = 5.5
default: break
}
node.physicsBody?.mass = mass
worldRoot.addChildNode(node)
props.append(PropData(node: node, kind: item, hp: hp))
}
private func colorMat(_ color: UIColor, metal: CGFloat = 0.05) -> SCNMaterial {
let m = SCNMaterial()
m.diffuse.contents = color
m.metalness.contents = metal
return m
}
private func buildNpcNode(_ type: SpawnItem) -> SCNNode {
let root = SCNNode()
root.name = "npc"
let color: UIColor = (type == .combineSoldier) ? .darkGray : (type == .citizen ? .systemBlue : .systemGreen)
let torso = SCNNode(geometry: SCNBox(width: 0.58, height: 0.85, length: 0.34, chamferRadius: 0.05))
torso.position = SCNVector3(0, 1.15, 0)
torso.geometry?.materials = [colorMat(color)]
root.addChildNode(torso)
let head = SCNNode(geometry: SCNBox(width: 0.40, height: 0.40, length: 0.40, chamferRadius: 0.08))
head.position = SCNVector3(0, 1.78, 0)
head.geometry?.materials = [colorMat(type == .combineSoldier ? .black : UIColor(red: 0.9, green: 0.72, blue: 0.58, alpha: 1))]
root.addChildNode(head)
let legs = SCNNode(geometry: SCNBox(width: 0.48, height: 0.75, length: 0.28, chamferRadius: 0.03))
legs.position = SCNVector3(0, 0.38, 0)
legs.geometry?.materials = [colorMat(.darkGray)]
root.addChildNode(legs)
return root
}
// MARK: - Weapon Actions & Physics
private func triggerPrimaryAction() {
guard fireCooldown <= 0, reloadTimer <= 0 else { return }
let w = currentWeapon
if w == .physgun || w == .gravgun {
if heldNode != nil {
if w == .gravgun, let body = heldNode?.physicsBody {
let dir = lookDirection()
releaseHeldObject()
body.applyForce(SCNVector3(dir.x * 48, dir.y * 48 + 4, dir.z * 48), asImpulse: true)
weaponRecoil = 0.14
} else {
releaseHeldObject()
}
} else {
grabObjectInFront()
}
fireCooldown = 0.22
return
}
if w == .toolgun {
let hitPos = raycastTargetPoint(maxDist: 18)
spawnEntity(lastSpawnItem, at: SCNVector3(hitPos.x, hitPos.y + 0.8, hitPos.z))
weaponRecoil = 0.08
fireCooldown = 0.25
return
}
if w == .crowbar || w == .stunstick {
swingProgress = 1.0
fireCooldown = w.fireRate
performMeleeHit(damage: w == .stunstick ? 45 : 30)
return
}
// Firearms
let currentAmmo = ammoMap[w] ?? 0
if currentAmmo <= 0 {
startReload()
return
}
ammoMap[w] = currentAmmo - 1
updateHUDLabels()
fireCooldown = w.fireRate
weaponRecoil = (w == .revolver || w == .shotgun || w == .rpg) ? 0.16 : 0.06
muzzleFlashNode.isHidden = false
DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) { [weak self] in
self?.muzzleFlashNode.isHidden = true
}
let dir = lookDirection()
let start = SCNVector3(playerPos.x + dir.x * 0.8, playerPos.y + eyeHeight - 0.1, playerPos.z + dir.z * 0.8)
if w == .shotgun {
for _ in 0..<6 {
let spread = SCNVector3(
dir.x + Float.random(in: -0.08...0.08),
dir.y + Float.random(in: -0.08...0.08),
dir.z + Float.random(in: -0.08...0.08)
)
spawnProjectile(at: start, dir: spread, speed: 55, damage: 16, explosive: false)
}
} else if w == .rpg {
spawnProjectile(at: start, dir: dir, speed: 28, damage: 180, explosive: true)
} else if w == .crossbow {
spawnProjectile(at: start, dir: dir, speed: 75, damage: 120, explosive: false)
} else {
let dmg: Float = (w == .revolver) ? 65 : (w == .ar2 ? 24 : 18)
spawnProjectile(at: start, dir: dir, speed: 68, damage: dmg, explosive: false)
}
}
private func spawnProjectile(at pos: SCNVector3, dir: SCNVector3, speed: Float, damage: Float, explosive: Bool) {
let proj = SCNNode(geometry: SCNSphere(radius: explosive ? 0.12 : 0.04))
proj.position = pos
proj.geometry?.materials = [colorMat(explosive ? .systemRed : .systemYellow)]
worldRoot.addChildNode(proj)
projectiles.append(Projectile(node: proj, vel: SCNVector3(dir.x * speed, dir.y * speed, dir.z * speed), life: 2.2, damage: damage, isExplosive: explosive))
}
private func performMeleeHit(damage: Float) {
let dir = lookDirection()
let end = SCNVector3(playerPos.x + dir.x * 2.6, playerPos.y + eyeHeight + dir.y * 2.6, playerPos.z + dir.z * 2.6)
let hits = scene.physicsWorld.rayTestWithSegment(from: SCNVector3(playerPos.x, playerPos.y + eyeHeight, playerPos.z), to: end, options: nil)
for hit in hits {
if let root = findEntityRoot(hit.node) {
root.physicsBody?.applyForce(SCNVector3(dir.x * 16, 4, dir.z * 16), asImpulse: true)
damageEntity(root, amount: damage)
break
}
}
}
private func grabObjectInFront() {
let dir = lookDirection()
let start = SCNVector3(playerPos.x, playerPos.y + eyeHeight, playerPos.z)
let end = SCNVector3(start.x + dir.x * 16, start.y + dir.y * 16, start.z + dir.z * 16)
let hits = scene.physicsWorld.rayTestWithSegment(from: start, to: end, options: nil)
for hit in hits {
if let target = findEntityRoot(hit.node), target.physicsBody?.type != .static {
heldNode = target
heldDistance = max(2.2, min(12.0, Float(hypot(hit.worldCoordinates.x - start.x, hit.worldCoordinates.z - start.z))))
target.physicsBody?.isAffectedByGravity = false
if let idx = props.firstIndex(where: { $0.node === target }) { props[idx].frozen = false }
createPhysBeam()
break
}
}
}
private func freezeHeldObject() {
guard let node = heldNode else { return }
node.physicsBody?.type = .static
if let idx = props.firstIndex(where: { $0.node === node }) {
props[idx].frozen = true
}
heldNode = nil
physBeamNode?.removeFromParentNode()
physBeamNode = nil
}
private func releaseHeldObject() {
if let node = heldNode {
node.physicsBody?.type = .dynamic
node.physicsBody?.isAffectedByGravity = true
}
heldNode = nil
physBeamNode?.removeFromParentNode()
physBeamNode = nil
}
private func createPhysBeam() {
physBeamNode?.removeFromParentNode()
let beam = SCNNode(geometry: SCNCylinder(radius: 0.025, height: 1.0))
let mat = SCNMaterial()
let c = currentWeapon == .physgun ? UIColor.cyan : UIColor.orange
mat.diffuse.contents = c; mat.emission.contents = c
beam.geometry?.materials = [mat]
worldRoot.addChildNode(beam)
physBeamNode = beam
}
private func startReload() {
let w = currentWeapon
guard w.magSize > 0, (ammoMap[w] ?? 0) < w.magSize, reloadTimer <= 0 else { return }
reloadTimer = 1.1
}
private func findEntityRoot(_ node: SCNNode) -> SCNNode? {
var curr: SCNNode? = node
while let n = curr {
if n.name == "prop" || n.name == "npc" { return n }
curr = n.parent
}
return nil
}
private func raycastTargetPoint(maxDist: Float) -> SCNVector3 {
let dir = lookDirection()
let start = SCNVector3(playerPos.x, playerPos.y + eyeHeight, playerPos.z)
let end = SCNVector3(start.x + dir.x * maxDist, start.y + dir.y * maxDist, start.z + dir.z * maxDist)
if let hit = scene.physicsWorld.rayTestWithSegment(from: start, to: end, options: nil).first {
return hit.worldCoordinates
}
return SCNVector3(start.x + dir.x * 5, 0.5, start.z + dir.z * 5)
}
private func damageEntity(_ node: SCNNode, amount: Float) {
if let idx = props.firstIndex(where: { $0.node === node }) {
props[idx].hp -= amount
if props[idx].hp <= 0 {
let pos = node.presentation.position
let isExplosive = props[idx].kind == .explosiveBarrel
node.removeFromParentNode()
props.remove(at: idx)
if isExplosive { triggerExplosion(at: pos) }
}
} else if let idx = npcs.firstIndex(where: { $0.node === node }) {
npcs[idx].hp -= amount
if npcs[idx].hp <= 0 {
node.removeFromParentNode()
npcs.remove(at: idx)
}
}
}
private func triggerExplosion(at center: SCNVector3) {
for p in props {
let pos = p.node.presentation.position
let dx = pos.x - center.x, dy = pos.y - center.y, dz = pos.z - center.z
let dist = sqrt(dxdx + dydy + dz*dz)
if dist < 8.0 && dist > 0.01 {
let force = (1.0 - dist / 8.0) * 38.0
p.node.physicsBody?.type = .dynamic
p.node.physicsBody?.applyForce(SCNVector3((dx/dist)*force, force * 0.7, (dz/dist)*force), asImpulse: true)
}
}
}
private func lookDirection() -> SCNVector3 {
let cp = cos(pitch)
return SCNVector3(-sin(yaw) * cp, sin(pitch), -cos(yaw) * cp)
}
// MARK: - Game Loop (Physics, Bunny Hop, Weapons)
func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
let dt = Float(min(0.05, max(0.001, time - lastTime)))
lastTime = time
if fireCooldown > 0 { fireCooldown -= dt }
if isFiringHeld && (currentWeapon == .smg || currentWeapon == .ar2) {
triggerPrimaryAction()
}
if reloadTimer > 0 {
reloadTimer -= dt
if reloadTimer <= 0 {
ammoMap[currentWeapon] = currentWeapon.magSize
DispatchQueue.main.async { self.updateHUDLabels() }
}
}
// Player Movement + Source Engine Bunny Hop
let forwardX = -sin(yaw)
let forwardZ = -cos(yaw)
let rightX = cos(yaw)
let rightZ = -sin(yaw)
let wishX = rightX * Float(moveInput.x) + forwardX * Float(-moveInput.y)
let wishZ = rightZ * Float(moveInput.x) + forwardZ * Float(-moveInput.y)
let wishLen = sqrt(wishX * wishX + wishZ * wishZ)
let normX = wishLen > 0.01 ? wishX / wishLen : 0
let normZ = wishLen > 0.01 ? wishZ / wishLen : 0
if isGrounded {
// Ground friction unless jumping immediately (Bhop window!)
if jumpQueued {
playerVel.y = 7.4
isGrounded = false
// Bhop speed boost when chaining jumps while moving
if wishLen > 0.1 {
let currentSpeed = sqrt(playerVel.x * playerVel.x + playerVel.z * playerVel.z)
let boosted = min(maxBhopSpeed, max(baseWalkSpeed * 1.18, currentSpeed * 1.14))
playerVel.x = normX * boosted
playerVel.z = normZ * boosted
}
} else {
let targetSpeed = baseWalkSpeed * min(1.0, wishLen)
playerVel.x += (normX * targetSpeed - playerVel.x) * min(1.0, dt * 14.0)
playerVel.z += (normZ * targetSpeed - playerVel.z) * min(1.0, dt * 14.0)
}
} else {
// Air-strafing acceleration (classic GMod/CS air control)
if wishLen > 0.05 {
let projVel = playerVel.x * normX + playerVel.z * normZ
let addSpeed = max(0, min(3.2 - projVel, 28.0 * dt))
playerVel.x += normX * addSpeed
playerVel.z += normZ * addSpeed
}
playerVel.y -= 19.5 * dt
}
playerPos.x += playerVel.x * dt
playerPos.y += playerVel.y * dt
playerPos.z += playerVel.z * dt
if playerPos.y <= 0.0 {
playerPos.y = 0.0
playerVel.y = 0.0
isGrounded = true
}
// Camera & Weapon Bob
cameraNode.position = SCNVector3(playerPos.x, playerPos.y + eyeHeight, playerPos.z)
cameraNode.eulerAngles = SCNVector3(pitch, yaw, 0)
let horizSpeed = sqrt(playerVel.x * playerVel.x + playerVel.z * playerVel.z)
if isGrounded && horizSpeed > 0.5 {
walkBobPhase += dt * horizSpeed * 1.6
}
weaponRecoil = max(0, weaponRecoil - dt * 0.65)
if swingProgress > 0 { swingProgress = max(0, swingProgress - dt * 3.8) }
let bobX = cos(walkBobPhase) * 0.012
let bobY = abs(sin(walkBobPhase)) * 0.014
let reloadDip: Float = reloadTimer > 0 ? sin((reloadTimer / 1.1) * Float.pi) * 0.18 : 0
weaponRoot.position = SCNVector3(0.30 + bobX, -0.28 - bobY - reloadDip, -0.55 + weaponRecoil)
weaponRoot.eulerAngles = SCNVector3(weaponRecoil * 1.4 - sin(swingProgress * Float.pi) * 0.85, 0, 0)
// Physgun / Gravity Gun Hold
if let held = heldNode {
let dir = lookDirection()
let targetPos = SCNVector3(
playerPos.x + dir.x * heldDistance,
playerPos.y + eyeHeight + dir.y * heldDistance,
playerPos.z + dir.z * heldDistance
)
let cur = held.presentation.position
held.physicsBody?.velocity = SCNVector3(
(targetPos.x - cur.x) * 14.0,
(targetPos.y - cur.y) * 14.0,
(targetPos.z - cur.z) * 14.0
)
if let beam = physBeamNode {
let muzzleWorld = weaponRoot.convertPosition(SCNVector3(0, 0.02, -0.4), to: worldRoot)
let dx = cur.x - muzzleWorld.x, dy = cur.y - muzzleWorld.y, dz = cur.z - muzzleWorld.z
let dist = max(0.1, sqrt(dxdx + dydy + dz*dz))
beam.position = SCNVector3((muzzleWorld.x + cur.x)*0.5, (muzzleWorld.y + cur.y)*0.5, (muzzleWorld.z + cur.z)*0.5)
beam.scale = SCNVector3(1, dist, 1)
beam.look(at: cur, up: worldRoot.worldUp, localFront: SCNVector3(0, 1, 0))
}
}
// Update Projectiles
for i in (0..<projectiles.count).reversed() {
projectiles[i].life -= dt
let p = projectiles[i]
let nextPos = SCNVector3(p.node.position.x + p.vel.x * dt, p.node.position.y + p.vel.y * dt, p.node.position.z + p.vel.z * dt)
let hits = scene.physicsWorld.rayTestWithSegment(from: p.node.position, to: nextPos, options: nil)
if let hit = hits.first {
if p.isExplosive { triggerExplosion(at: hit.worldCoordinates) }
if let root = findEntityRoot(hit.node) {
root.physicsBody?.applyForce(SCNVector3(p.vel.x * 0.25, 2.5, p.vel.z * 0.25), asImpulse: true)
damageEntity(root, amount: p.damage)
}
p.node.removeFromParentNode()
projectiles.remove(at: i)
} else if p.life <= 0 {
p.node.removeFromParentNode()
projectiles.remove(at: i)
} else {
p.node.position = nextPos
}
}
DispatchQueue.main.async {
self.speedLabel.text = String(format: "SPD: %.0f u/s", horizSpeed * 42)
}
}
// MARK: - Multi-Touch Controls (Walk + Simultaneous Camera Rotation)
override func touchesBegan(_ touches: Set, with event: UIEvent?) {
let halfW = view.bounds.width * 0.45
for t in touches {
let loc = t.location(in: hudView)
if let hit = hudView.hitTest(loc, with: event), hit is UIButton { continue }
if loc.x < halfW && stickTouch == nil {
stickTouch = t
stickOrigin = loc
stickBase.center = loc
stickKnob.center = loc
stickBase.alpha = 0.85
} else if lookTouch == nil {
lookTouch = t
lastLookPoint = loc
}
}
}
override func touchesMoved(_ touches: Set, with event: UIEvent?) {
for t in touches {
let loc = t.location(in: hudView)
if t === stickTouch, let origin = stickOrigin {
let maxR: CGFloat = 50
let dx = loc.x - origin.x
let dy = loc.y - origin.y
let dist = min(hypot(dx, dy), maxR)
let ang = atan2(dy, dx)
stickKnob.center = CGPoint(x: origin.x + cos(ang) * dist, y: origin.y + sin(ang) * dist)
moveInput = CGPoint(x: (cos(ang) * dist) / maxR, y: (sin(ang) * dist) / maxR)
} else if t === lookTouch, let prev = lastLookPoint {
let sens: Float = 0.0058
yaw -= Float(loc.x - prev.x) * sens
pitch = max(-1.45, min(1.45, pitch - Float(loc.y - prev.y) * sens))
lastLookPoint = loc
}
}
}
override func touchesEnded(_ touches: Set, with event: UIEvent?) { endTouches(touches) }
override func touchesCancelled(_ touches: Set, with event: UIEvent?) { endTouches(touches) }
private func endTouches(_ touches: Set) {
for t in touches {
if t === stickTouch {
stickTouch = nil; stickOrigin = nil; moveInput = .zero
stickBase.alpha = 0.35
stickBase.center = CGPoint(x: 105, y: view.bounds.height - 105)
stickKnob.center = stickBase.center
} else if t === lookTouch {
lookTouch = nil; lastLookPoint = nil
}
}
}
// MARK: - Modern Mobile HUD
private func setupHUD() {
hudView = UIView(frame: view.bounds)
hudView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
hudView.isMultipleTouchEnabled = true
view.addSubview(hudView)
let w = view.bounds.width
let h = view.bounds.height
// Crosshair
let cross = UIView(frame: CGRect(x: w0.5 - 2, y: h0.5 - 2, width: 4, height: 4))
cross.backgroundColor = .white
cross.layer.cornerRadius = 2
hudView.addSubview(cross)
// Floating Stick Visuals
stickBase = UIView(frame: CGRect(x: 0, y: 0, width: 110, height: 110))
stickBase.center = CGPoint(x: 105, y: h - 105)
stickBase.backgroundColor = UIColor.black.withAlphaComponent(0.3)
stickBase.layer.cornerRadius = 55
stickBase.layer.borderWidth = 1.5
stickBase.layer.borderColor = UIColor.white.withAlphaComponent(0.35).cgColor
stickBase.isUserInteractionEnabled = false
hudView.addSubview(stickBase)
stickKnob = UIView(frame: CGRect(x: 0, y: 0, width: 46, height: 46))
stickKnob.center = stickBase.center
stickKnob.backgroundColor = UIColor.white.withAlphaComponent(0.65)
stickKnob.layer.cornerRadius = 23
stickKnob.isUserInteractionEnabled = false
hudView.addSubview(stickKnob)
// Top Info Labels
weaponLabel = makeHUDLabel(frame: CGRect(x: 20, y: 14, width: 240, height: 22), text: currentWeapon.rawValue)
ammoLabel = makeHUDLabel(frame: CGRect(x: 20, y: 36, width: 200, height: 20), text: "AMMO: INF")
speedLabel = makeHUDLabel(frame: CGRect(x: w*0.5 - 70, y: 14, width: 140, height: 20), text: "SPD: 0 u/s")
speedLabel.textAlignment = .center
hudView.addSubview(weaponLabel); hudView.addSubview(ammoLabel); hudView.addSubview(speedLabel)
// Top Right: Spawn Menu (Q) + Map Switch + Weapon Cycle
let qBtn = makeCircleBtn(symbol: "shippingbox.fill", size: 48, tint: .systemYellow)
qBtn.center = CGPoint(x: w - 44, y: 40)
qBtn.addTarget(self, action: #selector(toggleSpawnMenu), for: .touchUpInside)
hudView.addSubview(qBtn)
let nextWepBtn = makeCircleBtn(symbol: "arrow.triangle.2.circlepath", size: 48, tint: .white)
nextWepBtn.center = CGPoint(x: w - 104, y: 40)
nextWepBtn.addTarget(self, action: #selector(cycleWeapon), for: .touchUpInside)
hudView.addSubview(nextWepBtn)
let mapBtn = makeCircleBtn(symbol: "map.fill", size: 48, tint: .systemGreen)
mapBtn.center = CGPoint(x: w - 164, y: 40)
mapBtn.addTarget(self, action: #selector(switchMap), for: .touchUpInside)
hudView.addSubview(mapBtn)
// Bottom Right Action Cluster (Fire, Jump/Bhop, Freeze, Reload)
let fireBtn = makeCircleBtn(symbol: "scope", size: 78, tint: .systemOrange)
fireBtn.center = CGPoint(x: w - 68, y: h - 76)
fireBtn.addTarget(self, action: #selector(onFireDown), for: .touchDown)
fireBtn.addTarget(self, action: #selector(onFireUp), for: [.touchUpInside, .touchUpOutside, .touchCancel])
hudView.addSubview(fireBtn)
let jumpBtn = makeCircleBtn(symbol: "arrow.up", size: 58, tint: .white)
jumpBtn.center = CGPoint(x: w - 154, y: h - 62)
jumpBtn.addTarget(self, action: #selector(onJumpDown), for: .touchDown)
jumpBtn.addTarget(self, action: #selector(onJumpUp), for: [.touchUpInside, .touchUpOutside, .touchCancel])
hudView.addSubview(jumpBtn)
let freezeBtn = makeCircleBtn(symbol: "snowflake", size: 50, tint: .systemCyan)
freezeBtn.center = CGPoint(x: w - 62, y: h - 162)
freezeBtn.addTarget(self, action: #selector(onFreezeTap), for: .touchUpInside)
hudView.addSubview(freezeBtn)
let reloadBtn = makeCircleBtn(symbol: "arrow.clockwise", size: 50, tint: .white)
reloadBtn.center = CGPoint(x: w - 144, y: h - 134)
reloadBtn.addTarget(self, action: #selector(onReloadTap), for: .touchUpInside)
hudView.addSubview(reloadBtn)
}
private func makeCircleBtn(symbol: String, size: CGFloat, tint: UIColor) -> UIButton {
let b = UIButton(type: .system)
b.frame = CGRect(x: 0, y: 0, width: size, height: size)
b.backgroundColor = UIColor.black.withAlphaComponent(0.45)
b.layer.cornerRadius = size * 0.5
b.layer.borderWidth = 1.5
b.layer.borderColor = UIColor.white.withAlphaComponent(0.35).cgColor
b.tintColor = tint
let cfg = UIImage.SymbolConfiguration(pointSize: size * 0.42, weight: .bold)
b.setImage(UIImage(systemName: symbol, withConfiguration: cfg), for: .normal)
return b
}
private func makeHUDLabel(frame: CGRect, text: String) -> UILabel {
let l = UILabel(frame: frame)
l.text = text
l.textColor = .white
l.font = .monospacedSystemFont(ofSize: 14, weight: .bold)
l.layer.shadowColor = UIColor.black.cgColor
l.layer.shadowOpacity = 0.8
l.layer.shadowRadius = 2
l.layer.shadowOffset = CGSize(width: 1, height: 1)
return l
}
private func updateHUDLabels() {
weaponLabel?.text = currentWeapon.rawValue.uppercased()
if currentWeapon.magSize > 0 {
ammoLabel?.text = "AMMO: (ammoMap[currentWeapon] ?? 0) / (currentWeapon.magSize)"
} else {
ammoLabel?.text = "AMMO: INF"
}
}
// MARK: - Button Handlers
@objc private func onFireDown() { isFiringHeld = true; triggerPrimaryAction() }
@objc private func onFireUp() { isFiringHeld = false }
@objc private func onJumpDown() { jumpQueued = true }
@objc private func onJumpUp() { jumpQueued = false }
@objc private func onFreezeTap() { freezeHeldObject() }
@objc private func onReloadTap() { startReload() }
@objc private func cycleWeapon() {
releaseHeldObject()
currentWeaponIndex = (currentWeaponIndex + 1) % allWeapons.count
rebuildWeaponModel()
}
@objc private func switchMap() {
loadMap(currentMap == .construct ? .flatgrass : .construct)
}
@objc private func toggleSpawnMenu() {
if let existing = spawnOverlay {
existing.removeFromParentNode()
existing.removeFromSuperview()
spawnOverlay = nil
return
}
let overlay = UIView(frame: view.bounds.insetBy(dx: 60, dy: 45))
overlay.backgroundColor = UIColor(white: 0.1, alpha: 0.92)
overlay.layer.cornerRadius = 14
overlay.layer.borderWidth = 1.5
overlay.layer.borderColor = UIColor.systemBlue.cgColor
let scroll = UIScrollView(frame: overlay.bounds.insetBy(dx: 12, dy: 44))
overlay.addSubview(scroll)
let closeBtn = UIButton(type: .system)
closeBtn.frame = CGRect(x: overlay.bounds.width - 75, y: 8, width: 65, height: 30)
closeBtn.setTitle("CLOSE", for: .normal)
closeBtn.tintColor = .systemRed
closeBtn.addTarget(self, action: #selector(toggleSpawnMenu), for: .touchUpInside)
overlay.addSubview(closeBtn)
let cols = 4
let pad: CGFloat = 8
let btnW = (scroll.bounds.width - pad * CGFloat(cols + 1)) / CGFloat(cols)
let btnH: CGFloat = 44
for (i, item) in SpawnItem.allCases.enumerated() {
let r = i / cols, c = i % cols
let btn = UIButton(type: .system)
btn.frame = CGRect(x: pad + CGFloat(c)(btnW + pad), y: pad + CGFloat(r)(btnH + pad), width: btnW, height: btnH)
btn.backgroundColor = item.isWeapon ? UIColor.systemOrange.withAlphaComponent(0.25) : (item.isNpc ? UIColor.systemGreen.withAlphaComponent(0.25) : UIColor.white.withAlphaComponent(0.12))
btn.layer.cornerRadius = 8
btn.setTitle(item.rawValue, for: .normal)
btn.titleLabel?.font = .systemFont(ofSize: 12, weight: .semibold)
btn.tintColor = .white
btn.tag = i
btn.addTarget(self, action: #selector(onSpawnItemSelected(_:)), for: .touchUpInside)
scroll.addSubview(btn)
}
let rows = (SpawnItem.allCases.count + cols - 1) / cols
scroll.contentSize = CGSize(width: scroll.bounds.width, height: CGFloat(rows) * (btnH + pad) + pad)
hudView.addSubview(overlay)
spawnOverlay = overlay
}
@objc private func onSpawnItemSelected(_ sender: UIButton) {
let item = SpawnItem.allCases[sender.tag]
lastSpawnItem = item
let pos = raycastTargetPoint(maxDist: 10)
spawnEntity(item, at: SCNVector3(pos.x, pos.y + 0.9, pos.z))
toggleSpawnMenu()
}
}
private extension UIView {
func removeFromParentNode() {}
}
