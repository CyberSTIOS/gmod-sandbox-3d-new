import UIKit
import SceneKit

final class GameViewController: UIViewController, SCNSceneRendererDelegate {

    // MARK: - Types
    private enum MapId: String, CaseIterable {
        case construct = "gm_construct"
        case flatgrass = "gm_flatgrass"
    }

    private enum SpawnItem: String, CaseIterable {
        case woodPlatform = "Wooden Platform"
        case woodPlank = "Wooden Plank"
        case steelBeam = "Steel Beam"
        case concreteSlab = "Concrete Slab"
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
        case containerBox = "Cargo Container"
        case barrel = "Explosive Barrel"
        case toxicBarrel = "Toxic Barrel"

        case citizen = "Citizen"
        case zombie = "Zombie"
        case fastZombie = "Fast Zombie"
        case armedNpc = "Armed NPC"
        case combineNpc = "Combine NPC"
        case bomberNpc = "Bomber NPC"

        case physgun = "Physgun"
        case crowbar = "Crowbar"
        case pistol = "Pistol"
        case shotgun = "Shotgun"
        case machineGun = "Machine Gun"
        case grenadeLauncher = "Grenade Launcher"

        var isWeapon: Bool {
            switch self {
            case .physgun, .crowbar, .pistol, .shotgun, .machineGun, .grenadeLauncher:
                return true
            default:
                return false
            }
        }

        var isNpc: Bool {
            switch self {
            case .citizen, .zombie, .fastZombie, .armedNpc, .combineNpc, .bomberNpc:
                return true
            default:
                return false
            }
        }

        var badge: String {
            switch self {
            case .woodPlatform: return "PLT"
            case .woodPlank: return "PLK"
            case .steelBeam: return "BEM"
            case .concreteSlab: return "SLB"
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
            case .containerBox: return "CNT"
            case .barrel: return "TNT"
            case .toxicBarrel: return "TOX"
            case .citizen: return "NPC"
            case .zombie: return "ZMB"
            case .fastZombie: return "FST"
            case .armedNpc: return "GUN"
            case .combineNpc: return "CMB"
            case .bomberNpc: return "BMB"
            case .physgun: return "PHY"
            case .crowbar: return "CRW"
            case .pistol: return "PST"
            case .shotgun: return "SHT"
            case .machineGun: return "MG"
            case .grenadeLauncher: return "GL"
            }
        }

        var magSize: Int {
            switch self {
            case .pistol: return 15
            case .shotgun: return 6
            case .machineGun: return 45
            case .grenadeLauncher: return 4
            default: return 0
            }
        }
    }

    private struct NpcData {
        let node: SCNNode
        var hp: Float
        let isHostile: Bool
        let moveSpeed: Float
        var frozen: Bool = false
        var walkPhase: Float = 0
    }

    private struct PropData {
        let node: SCNNode
        let kind: SpawnItem
        var hp: Float
        var frozen: Bool = false
    }

    private struct BulletProj {
        let node: SCNNode
        let vel: SCNVector3
        var life: Float
        let damage: Float
        let force: Float
    }

    private struct GrenadeProj {
        let node: SCNNode
        var life: Float
    }

    // MARK: - Scene & Player
    private var sceneView: SCNView!
    private var scene: SCNScene!
    private var worldRoot: SCNNode!
    private var cameraNode: SCNNode!
    private var weaponRoot: SCNNode!
    private var weaponMeshGroup: SCNNode!
    private var magazineNode: SCNNode?
    private var muzzleFlashNode: SCNNode!
    private var physMuzzleNode: SCNNode!
    private var physBeamGroup: SCNNode?

    private var currentMap: MapId = .construct
    private var playerPos = SCNVector3(0, 1.8, 16)
    private var playerVelY: Float = 0
    private var dashTimer: Float = 0
    private var dashDirX: Float = 0
    private var dashDirZ: Float = -1
    private var yaw: Float = 0
    private var pitch: Float = -0.05
    private let playerEyeHeight: Float = 1.75
    private var moveInput = CGPoint.zero
    private var isPausedGame = false
    private var isInMainMenu = true
    private var isEditingControls = false

    // Settings
    private var fpsLock: Int = 60
    private var bigTopLeftFireButton: Bool = false

    // Weapon & Animation state
    private var slots: [SpawnItem?] = [.physgun, .crowbar, .pistol, .shotgun, .machineGun, .grenadeLauncher]
    private var selectedSlot: Int = 0
    private var ammoByWeapon: [SpawnItem: Int] = [
        .pistol: 15,
        .shotgun: 6,
        .machineGun: 45,
        .grenadeLauncher: 4
    ]
    private var reloadTimer: Float = 0
    private let reloadDuration: Float = 1.15
    private var inspectTimer: Float = 0
    private let inspectDuration: Float = 1.45
    private var fireCooldown: Float = 0
    private var weaponSwingProgress: Float = 0
    private var weaponRecoil: Float = 0
    private var muzzleFlashTimer: Float = 0
    private var heldNode: SCNNode?
    private var heldIsNpc: Bool = false
    private var heldDistance: Float = 4.6
    private var walkBobPhase: Float = 0
    private var beamPulseTime: Float = 0

    // Multi-touch (stick + free look while moving)
    private var stickOrigin: CGPoint?
    private var stickTouchId: ObjectIdentifier?
    private var lookTouchId: ObjectIdentifier?
    private var lastLookPoint: CGPoint?

    // Entities & Projectiles
    private var npcs: [NpcData] = []
    private var props: [PropData] = []
    private var bullets: [BulletProj] = []
    private var grenades: [GrenadeProj] = []
    private var menuItemToButtonMap: [Int: SpawnItem] = [:]

    // HUD & Controls
    private var hudContainer: UIView!
    private var fpsLabel: UILabel!
    private var ammoLabel: UILabel!
    private var pauseButton: UIButton!
    private var slotsBar: UIStackView!
    private var slotButtons: [UIButton] = []
    private var plusButton: UIButton!
    private var physgunButton: UIButton!
    private var freezeButton: UIButton!
    private var reloadButton: UIButton!
    private var animButton: UIButton!
    private var jumpButton: UIButton!
    private var dashButton: UIButton!
    private var spawnActionButton: UIButton!
    private var actionButton: UIButton!
    private var bigFireButton: UIButton!

    private var controlScales: [String: CGFloat] = [:]
    private var controlCenters: [String: CGPoint] = [:]
    private var selectedEditableKey: String?
    private var controlsEditorBar: UIView?
    private var scaleValueLabel: UILabel?

    private var stickBaseView: UIView!
    private var stickKnobView: UIView!

    private var mainMenuOverlay: UIView?
    private var mapSelectOverlay: UIView?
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
        loadMap(currentMap)
        setupInitialEntities()
        setupHUD()
        showMainMenu()

        lastRenderTime = CACurrentMediaTime()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if hudContainer.bounds.width > 10 {
            if controlCenters.isEmpty {
                initializeDefaultControlPositions()
            }
            applyAllControlTransforms()
        }
    }

    override var prefersStatusBarHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .allButUpsideDown }

    // MARK: - Scene Setup
    private func setupScene() {
        sceneView = SCNView(frame: view.bounds)
        sceneView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        sceneView.backgroundColor = UIColor(red: 0.46, green: 0.70, blue: 0.92, alpha: 1.0)
        sceneView.preferredFramesPerSecond = fpsLock
        sceneView.rendersContinuously = true
        sceneView.antialiasingMode = .multisampling4X
        sceneView.delegate = self
        sceneView.allowsCameraControl = false
        sceneView.isMultipleTouchEnabled = true
        view.addSubview(sceneView)

        scene = SCNScene()
        scene.physicsWorld.gravity = SCNVector3(0, -14.5, 0)
        scene.fogStartDistance = 42
        scene.fogEndDistance = 135
        scene.fogColor = UIColor(red: 0.64, green: 0.80, blue: 0.94, alpha: 1.0)
        scene.fogDensityExponent = 1.2
        sceneView.scene = scene

        worldRoot = SCNNode()
        scene.rootNode.addChildNode(worldRoot)

        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 760
        ambient.light?.color = UIColor(red: 0.90, green: 0.95, blue: 1.0, alpha: 1.0)
        scene.rootNode.addChildNode(ambient)

        let sun = SCNNode()
        sun.light = SCNLight()
        sun.light?.type = .directional
        sun.light?.intensity = 1550
        sun.light?.color = UIColor(red: 1.0, green: 0.96, blue: 0.88, alpha: 1.0)
        sun.light?.castsShadow = true
        sun.light?.shadowMapSize = CGSize(width: 2048, height: 2048)
        sun.light?.shadowRadius = 2.5
        sun.light?.shadowSampleCount = 4
        sun.light?.shadowBias = 0.015
        sun.eulerAngles = SCNVector3(-Float.pi / 3.2, Float.pi / 4.2, 0)
        scene.rootNode.addChildNode(sun)

        let rim = SCNNode()
        rim.light = SCNLight()
        rim.light?.type = .directional
        rim.light?.intensity = 380
        rim.light?.color = UIColor(red: 0.62, green: 0.80, blue: 1.0, alpha: 1.0)
        rim.eulerAngles = SCNVector3(-Float.pi / 5.0, -Float.pi * 0.72, 0)
        scene.rootNode.addChildNode(rim)
    }

    private func setupCameraAndWeapon() {
        cameraNode = SCNNode()
        let cam = SCNCamera()
        cam.zNear = 0.05
        cam.zFar = 360
        cam.fieldOfView = 75
        cam.wantsHDR = true
        cam.bloomIntensity = 0.45
        cam.bloomThreshold = 0.85
        cam.bloomBlurRadius = 6.0
        cam.contrast = 1.06
        cam.saturation = 1.12
        cameraNode.camera = cam
        cameraNode.position = playerPos
        scene.rootNode.addChildNode(cameraNode)
        sceneView.pointOfView = cameraNode

        weaponRoot = SCNNode()
        weaponRoot.position = SCNVector3(0.32, -0.30, -0.58)
        cameraNode.addChildNode(weaponRoot)

        weaponMeshGroup = SCNNode()
        weaponRoot.addChildNode(weaponMeshGroup)

        physMuzzleNode = SCNNode()
        physMuzzleNode.position = SCNVector3(0, 0.02, -0.44)
        weaponRoot.addChildNode(physMuzzleNode)

        let flashGeo = SCNSphere(radius: 0.09)
        let flashMat = SCNMaterial()
        flashMat.diffuse.contents = UIColor.yellow
        flashMat.emission.contents = UIColor.orange
        flashMat.transparency = 0.85
        flashGeo.materials = [flashMat]
        muzzleFlashNode = SCNNode(geometry: flashGeo)
        muzzleFlashNode.position = SCNVector3(0, 0.03, -0.45)
        muzzleFlashNode.isHidden = true
        weaponRoot.addChildNode(muzzleFlashNode)

        rebuildWeaponModel()
    }

    // MARK: - Maps & Structures
    private func loadMap(_ mapId: MapId) {
        currentMap = mapId
        worldRoot.childNodes.forEach { $0.removeFromParentNode() }
        npcs.removeAll()
        props.removeAll()
        bullets.removeAll()
        grenades.removeAll()
        heldNode = nil
        heldIsNpc = false
        removePhysBeam()

        playerPos = SCNVector3(0, 1.8, 16)
        playerVelY = 0
        dashTimer = 0
        yaw = 0
        pitch = -0.05

        let grassMat = SCNMaterial()
        grassMat.diffuse.contents = UIColor(red: 0.24, green: 0.55, blue: 0.16, alpha: 1.0)
        grassMat.roughness.contents = 0.86

        let groundGeo = SCNBox(width: 150, height: 2, length: 150, chamferRadius: 0)
        groundGeo.materials = [grassMat]
        let groundNode = SCNNode(geometry: groundGeo)
        groundNode.position = SCNVector3(0, -1.0, 0)
        groundNode.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
        worldRoot.addChildNode(groundNode)

        let lineMat = SCNMaterial()
        lineMat.diffuse.contents = UIColor(red: 0.19, green: 0.45, blue: 0.13, alpha: 0.55)
        for idx in -4...4 {
            let coord = Float(idx) * 8.0
            let lineX = SCNNode(geometry: SCNBox(width: 80, height: 0.01, length: 0.08, chamferRadius: 0))
            lineX.position = SCNVector3(0, 0.006, coord)
            lineX.geometry?.materials = [lineMat]
            worldRoot.addChildNode(lineX)

            let lineZ = SCNNode(geometry: SCNBox(width: 0.08, height: 0.01, length: 80, chamferRadius: 0))
            lineZ.position = SCNVector3(coord, 0.006, 0)
            lineZ.geometry?.materials = [lineMat]
            worldRoot.addChildNode(lineZ)
        }

        let bladeMat = SCNMaterial()
        bladeMat.diffuse.contents = UIColor(red: 0.35, green: 0.68, blue: 0.21, alpha: 1.0)
        let bladeGeo = SCNBox(width: 0.05, height: 0.44, length: 0.02, chamferRadius: 0)
        bladeGeo.materials = [bladeMat]

        let grassCluster = SCNNode()
        for i in 0..<180 {
            let fi = Float(i)
            let angle: Float = fi * 2.39996
            let frac: Float = fi / 180.0
            let radius: Float = sqrt(frac) * 42.0
            let gx: Float = cos(angle) * radius
            let gz: Float = sin(angle) * radius

            let tuft = SCNNode()
            tuft.position = SCNVector3(gx, 0, gz)
            for b in 0..<3 {
                let fb = Float(b - 1)
                let blade = SCNNode(geometry: bladeGeo)
                blade.position = SCNVector3(fb * 0.04, 0.21, 0)
                blade.eulerAngles = SCNVector3(fb * 0.22, Float(b) * 0.7, 0.12)
                tuft.addChildNode(blade)
            }
            grassCluster.addChildNode(tuft)
        }
        worldRoot.addChildNode(grassCluster)

        if mapId == .construct {
            buildConstructEnvironment()
        } else {
            buildFlatgrassStructures()
        }
    }

    private func buildFlatgrassStructures() {
        buildStaticWoodPlatform(at: SCNVector3(-8.0, 1.2, 6.0), width: 6.5, depth: 5.5)
        buildStaticWoodPlatform(at: SCNVector3(-8.0, 2.5, 0.0), width: 5.5, depth: 5.0)
        buildHangarStructure(at: SCNVector3(14.0, 0, -6.0), width: 12.0, height: 6.5, length: 14.0)
        buildConcreteArchway(at: SCNVector3(0, 0, 4.0), span: 7.0, height: 5.0)
    }

    private func buildConstructEnvironment() {
        let sandMat = SCNMaterial()
        sandMat.diffuse.contents = UIColor(red: 0.80, green: 0.70, blue: 0.48, alpha: 1.0)
        sandMat.roughness.contents = 0.90

        let sandGeo = SCNBox(width: 18, height: 0.12, length: 24, chamferRadius: 0)
        sandGeo.materials = [sandMat]
        let sandNode = SCNNode(geometry: sandGeo)
        sandNode.position = SCNVector3(-16.0, 0.02, 12.0)
        worldRoot.addChildNode(sandNode)

        buildStaticWoodPlatform(at: SCNVector3(-9.5, 1.1, 4.0), width: 6.0, depth: 5.0)
        buildStaticWoodPlatform(at: SCNVector3(-9.5, 2.3, -1.5), width: 5.5, depth: 4.8)
        buildStaticWoodPlatform(at: SCNVector3(-5.0, 1.6, 8.5), width: 4.8, depth: 4.2)
        buildStaticWoodPlatform(at: SCNVector3(-3.0, 2.9, -4.5), width: 6.2, depth: 3.4)

        buildConcreteArchway(at: SCNVector3(-1.5, 0, 5.5), span: 6.5, height: 4.8)
        buildWatchtower(at: SCNVector3(-16.0, 0, -9.0))
        buildHangarStructure(at: SCNVector3(24.0, 0, 8.0), width: 11.0, height: 6.2, length: 13.0)

        let wallMat = SCNMaterial()
        wallMat.diffuse.contents = UIColor(red: 0.76, green: 0.72, blue: 0.60, alpha: 1.0)

        let backWall = SCNNode(geometry: SCNBox(width: 78, height: 6.8, length: 1.2, chamferRadius: 0.05))
        backWall.position = SCNVector3(0, 3.4, -26)
        backWall.geometry?.materials = [wallMat]
        backWall.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
        worldRoot.addChildNode(backWall)

        let leftWall = SCNNode(geometry: SCNBox(width: 1.2, height: 6.8, length: 64, chamferRadius: 0.05))
        leftWall.position = SCNVector3(-38, 3.4, 5)
        leftWall.geometry?.materials = [wallMat]
        leftWall.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
        worldRoot.addChildNode(leftWall)

        let rightWall = SCNNode(geometry: SCNBox(width: 1.2, height: 6.8, length: 64, chamferRadius: 0.05))
        rightWall.position = SCNVector3(38, 3.4, 5)
        rightWall.geometry?.materials = [wallMat]
        rightWall.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
        worldRoot.addChildNode(rightWall)

        let towerMat = SCNMaterial()
        towerMat.diffuse.contents = UIColor(white: 0.64, alpha: 1.0)
        let trimMat = SCNMaterial()
        trimMat.diffuse.contents = UIColor(white: 0.92, alpha: 1.0)
        let darkGlassMat = SCNMaterial()
        darkGlassMat.diffuse.contents = UIColor(red: 0.12, green: 0.20, blue: 0.28, alpha: 1.0)
        darkGlassMat.metalness.contents = 0.65

        let tower = SCNNode(geometry: SCNBox(width: 11.0, height: 24.0, length: 8.5, chamferRadius: 0.12))
        tower.position = SCNVector3(16.0, 12.0, -10.0)
        tower.geometry?.materials = [towerMat]
        tower.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
        worldRoot.addChildNode(tower)

        let roofCap = SCNNode(geometry: SCNBox(width: 11.6, height: 0.5, length: 9.1, chamferRadius: 0.06))
        roofCap.position = SCNVector3(16.0, 24.25, -10.0)
        roofCap.geometry?.materials = [trimMat]
        worldRoot.addChildNode(roofCap)

        let frontStrip = SCNNode(geometry: SCNBox(width: 4.2, height: 23.4, length: 0.3, chamferRadius: 0.02))
        frontStrip.position = SCNVector3(16.0, 11.8, -5.7)
        frontStrip.geometry?.materials = [trimMat]
        worldRoot.addChildNode(frontStrip)

        for row in 0..<10 {
            let wy: Float = 2.6 + Float(row) * 2.1
            let winRow = SCNNode(geometry: SCNBox(width: 9.8, height: 0.85, length: 0.25, chamferRadius: 0.02))
            winRow.position = SCNVector3(16.0, wy, -5.72)
            winRow.geometry?.materials = [darkGlassMat]
            worldRoot.addChildNode(winRow)
        }

        let midBldg = SCNNode(geometry: SCNBox(width: 9.5, height: 11.5, length: 8.0, chamferRadius: 0.1))
        midBldg.position = SCNVector3(2.5, 5.75, -13.0)
        midBldg.geometry?.materials = [trimMat]
        midBldg.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
        worldRoot.addChildNode(midBldg)

        for row in 0..<5 {
            let wy: Float = 2.2 + Float(row) * 1.9
            let panel = SCNNode(geometry: SCNBox(width: 8.2, height: 0.85, length: 0.25, chamferRadius: 0.02))
            panel.position = SCNVector3(2.5, wy, -8.95)
            panel.geometry?.materials = [darkGlassMat]
            worldRoot.addChildNode(panel)
        }

        let brickMat = SCNMaterial()
        brickMat.diffuse.contents = UIColor(red: 0.56, green: 0.22, blue: 0.16, alpha: 1.0)
        let roofMat = SCNMaterial()
        roofMat.diffuse.contents = UIColor(white: 0.22, alpha: 1.0)

        let bunker = SCNNode(geometry: SCNBox(width: 11.5, height: 3.4, length: 6.5, chamferRadius: 0.06))
        bunker.position = SCNVector3(11.0, 1.7, -2.5)
        bunker.geometry?.materials = [brickMat]
        bunker.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
        worldRoot.addChildNode(bunker)

        let bunkerRoof = SCNNode(geometry: SCNBox(width: 11.9, height: 0.38, length: 6.9, chamferRadius: 0.04))
        bunkerRoof.position = SCNVector3(11.0, 3.58, -2.5)
        bunkerRoof.geometry?.materials = [roofMat]
        worldRoot.addChildNode(bunkerRoof)

        let hillMat = SCNMaterial()
        hillMat.diffuse.contents = UIColor(red: 0.24, green: 0.48, blue: 0.18, alpha: 1.0)
        let distantTowerMat = SCNMaterial()
        distantTowerMat.diffuse.contents = UIColor(white: 0.56, alpha: 1.0)

        let bgCoords: [(Float, Float, Float, Float, Float)] = [
            (-24, 9.0, -38, 12, 18),
            (-8, 8.0, -42, 14, 16),
            (10, 11.0, -40, 13, 22),
            (28, 9.5, -36, 12, 19)
        ]
        for (bx, by, bz, bw, bh) in bgCoords {
            let bldg = SCNNode(geometry: SCNBox(width: CGFloat(bw), height: CGFloat(bh), length: 10, chamferRadius: 0.1))
            bldg.position = SCNVector3(bx, by, bz)
            bldg.geometry?.materials = [distantTowerMat]
            worldRoot.addChildNode(bldg)
        }

        let hill = SCNNode(geometry: SCNBox(width: 240, height: 14, length: 30, chamferRadius: 4))
        hill.position = SCNVector3(0, 3.5, -66)
        hill.geometry?.materials = [hillMat]
        worldRoot.addChildNode(hill)
    }

    private func buildStaticWoodPlatform(at center: SCNVector3, width: Float, depth: Float) {
        let woodMat = SCNMaterial()
        woodMat.diffuse.contents = UIColor(red: 0.58, green: 0.36, blue: 0.17, alpha: 1.0)
        let trimMat = SCNMaterial()
        trimMat.diffuse.contents = UIColor(red: 0.42, green: 0.25, blue: 0.11, alpha: 1.0)

        let deck = SCNNode(geometry: SCNBox(width: CGFloat(width), height: 0.26, length: CGFloat(depth), chamferRadius: 0.03))
        deck.position = center
        deck.geometry?.materials = [woodMat]
        deck.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
        worldRoot.addChildNode(deck)

        let rim = SCNNode(geometry: SCNBox(width: CGFloat(width + 0.12), height: 0.10, length: CGFloat(depth + 0.12), chamferRadius: 0.02))
        rim.position = SCNVector3(center.x, center.y - 0.08, center.z)
        rim.geometry?.materials = [trimMat]
        worldRoot.addChildNode(rim)

        let legGeo = SCNBox(width: 0.24, height: CGFloat(max(0.2, center.y)), length: 0.24, chamferRadius: 0.02)
        legGeo.materials = [trimMat]
        let legY: Float = center.y * 0.5
        let lx: Float = width * 0.42
        let lz: Float = depth * 0.42
        let corners: [(Float, Float)] = [(-lx, -lz), (lx, -lz), (-lx, lz), (lx, lz)]
        for (ox, oz) in corners {
            let leg = SCNNode(geometry: legGeo)
            leg.position = SCNVector3(center.x + ox, legY, center.z + oz)
            leg.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
            worldRoot.addChildNode(leg)
        }
    }

    private func buildConcreteArchway(at base: SCNVector3, span: Float, height: Float) {
        let concMat = SCNMaterial()
        concMat.diffuse.contents = UIColor(white: 0.62, alpha: 1.0)

        let pillarGeo = SCNBox(width: 0.7, height: CGFloat(height), length: 0.7, chamferRadius: 0.04)
        pillarGeo.materials = [concMat]

        let halfSpan: Float = span * 0.5
        let leftPillar = SCNNode(geometry: pillarGeo)
        leftPillar.position = SCNVector3(base.x - halfSpan, height * 0.5, base.z)
        leftPillar.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
        worldRoot.addChildNode(leftPillar)

        let rightPillar = SCNNode(geometry: pillarGeo)
        rightPillar.position = SCNVector3(base.x + halfSpan, height * 0.5, base.z)
        rightPillar.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
        worldRoot.addChildNode(rightPillar)

        let lintelGeo = SCNBox(width: CGFloat(span + 0.9), height: 0.65, length: 0.85, chamferRadius: 0.04)
        lintelGeo.materials = [concMat]
        let lintel = SCNNode(geometry: lintelGeo)
        lintel.position = SCNVector3(base.x, height + 0.25, base.z)
        lintel.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
        worldRoot.addChildNode(lintel)
    }

    private func buildWatchtower(at base: SCNVector3) {
        let steelMat = SCNMaterial()
        steelMat.diffuse.contents = UIColor(white: 0.35, alpha: 1.0)
        steelMat.metalness.contents = 0.75

        let cabinMat = SCNMaterial()
        cabinMat.diffuse.contents = UIColor(red: 0.30, green: 0.42, blue: 0.32, alpha: 1.0)

        let towerH: Float = 7.0
        for (ox, oz): (Float, Float) in [(-1.4, -1.4), (1.4, -1.4), (-1.4, 1.4), (1.4, 1.4)] {
            let post = SCNNode(geometry: SCNBox(width: 0.25, height: CGFloat(towerH), length: 0.25, chamferRadius: 0.02))
            post.position = SCNVector3(base.x + ox, towerH * 0.5, base.z + oz)
            post.geometry?.materials = [steelMat]
            post.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
            worldRoot.addChildNode(post)
        }

        let deck = SCNNode(geometry: SCNBox(width: 3.8, height: 0.3, length: 3.8, chamferRadius: 0.03))
        deck.position = SCNVector3(base.x, towerH, base.z)
        deck.geometry?.materials = [steelMat]
        deck.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
        worldRoot.addChildNode(deck)

        let cabin = SCNNode(geometry: SCNBox(width: 3.2, height: 2.2, length: 3.2, chamferRadius: 0.05))
        cabin.position = SCNVector3(base.x, towerH + 1.25, base.z)
        cabin.geometry?.materials = [cabinMat]
        worldRoot.addChildNode(cabin)
    }

    private func buildHangarStructure(at base: SCNVector3, width: Float, height: Float, length: Float) {
        let wallMat = SCNMaterial()
        wallMat.diffuse.contents = UIColor(red: 0.42, green: 0.48, blue: 0.54, alpha: 1.0)
        wallMat.metalness.contents = 0.5

        let stripeMat = SCNMaterial()
        stripeMat.diffuse.contents = UIColor(red: 0.88, green: 0.62, blue: 0.12, alpha: 1.0)

        let back = SCNNode(geometry: SCNBox(width: CGFloat(width), height: CGFloat(height), length: 0.4, chamferRadius: 0.03))
        back.position = SCNVector3(base.x, height * 0.5, base.z - length * 0.5)
        back.geometry?.materials = [wallMat]
        back.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
        worldRoot.addChildNode(back)

        let sideL = SCNNode(geometry: SCNBox(width: 0.4, height: CGFloat(height), length: CGFloat(length), chamferRadius: 0.03))
        sideL.position = SCNVector3(base.x - width * 0.5, height * 0.5, base.z)
        sideL.geometry?.materials = [wallMat]
        sideL.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
        worldRoot.addChildNode(sideL)

        let sideR = SCNNode(geometry: SCNBox(width: 0.4, height: CGFloat(height), length: CGFloat(length), chamferRadius: 0.03))
        sideR.position = SCNVector3(base.x + width * 0.5, height * 0.5, base.z)
        sideR.geometry?.materials = [wallMat]
        sideR.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
        worldRoot.addChildNode(sideR)

        let roof = SCNNode(geometry: SCNBox(width: CGFloat(width + 0.6), height: 0.35, length: CGFloat(length + 0.6), chamferRadius: 0.04))
        roof.position = SCNVector3(base.x, height + 0.15, base.z)
        roof.geometry?.materials = [wallMat]
        roof.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
        worldRoot.addChildNode(roof)

        let stripe = SCNNode(geometry: SCNBox(width: CGFloat(width - 0.6), height: 0.35, length: 0.45, chamferRadius: 0.02))
        stripe.position = SCNVector3(base.x, height - 0.6, base.z - length * 0.5)
        stripe.geometry?.materials = [stripeMat]
        worldRoot.addChildNode(stripe)
    }

    private func setupInitialEntities() {
        spawnEntity(.woodPlatform, at: SCNVector3(-2.5, 0.4, 9.5))
        spawnEntity(.steelBeam, at: SCNVector3(-1.5, 0.8, 7.5))
        spawnEntity(.crate, at: SCNVector3(2.5, 0.8, 8.0))
        spawnEntity(.barrel, at: SCNVector3(4.5, 0.9, 7.0))
        spawnEntity(.cube, at: SCNVector3(0.5, 0.8, 7.0))
        spawnEntity(.citizen, at: SCNVector3(5.5, 0, 5.0))
        spawnEntity(.zombie, at: SCNVector3(8.0, 0, 1.5))
        spawnEntity(.fastZombie, at: SCNVector3(-4.0, 0, 3.0))
        spawnEntity(.armedNpc, at: SCNVector3(10.0, 0, 4.0))
        spawnEntity(.combineNpc, at: SCNVector3(7.0, 0, -3.0))
        spawnEntity(.bomberNpc, at: SCNVector3(-6.5, 0, -2.0))
    }

    // MARK: - Weapon Models + Arms + Magazines
    private func rebuildWeaponModel() {
        weaponMeshGroup.childNodes.forEach { $0.removeFromParentNode() }
        magazineNode = nil

        let active = slots[selectedSlot] ?? .physgun
        let cylPitch: Float = Float.pi * 0.5

        let gloveMat = SCNMaterial()
        gloveMat.diffuse.contents = UIColor(red: 0.16, green: 0.17, blue: 0.19, alpha: 1.0)
        gloveMat.roughness.contents = 0.65

        let armSkinMat = SCNMaterial()
        armSkinMat.diffuse.contents = UIColor(red: 0.88, green: 0.68, blue: 0.52, alpha: 1.0)
        armSkinMat.roughness.contents = 0.65

        let forearm = SCNNode(geometry: SCNCylinder(radius: 0.036, height: 0.28))
        forearm.eulerAngles = SCNVector3(cylPitch - 0.18, 0.25, 0)
        forearm.position = SCNVector3(0.08, -0.10, 0.16)
        forearm.geometry?.materials = [armSkinMat]
        weaponMeshGroup.addChildNode(forearm)

        let glove = SCNNode(geometry: SCNBox(width: 0.078, height: 0.072, length: 0.11, chamferRadius: 0.02))
        glove.position = SCNVector3(0.02, -0.055, 0.03)
        glove.geometry?.materials = [gloveMat]
        weaponMeshGroup.addChildNode(glove)

        switch active {
        case .physgun:
            let shellMat = SCNMaterial()
            shellMat.diffuse.contents = UIColor(white: 0.36, alpha: 1.0)
            shellMat.metalness.contents = 0.65
            shellMat.roughness.contents = 0.35

            let darkFrameMat = SCNMaterial()
            darkFrameMat.diffuse.contents = UIColor(white: 0.16, alpha: 1.0)
            darkFrameMat.metalness.contents = 0.75

            let cyanCoreMat = SCNMaterial()
            cyanCoreMat.diffuse.contents = UIColor(red: 0.25, green: 0.94, blue: 1.0, alpha: 1.0)
            cyanCoreMat.emission.contents = UIColor(red: 0.14, green: 0.88, blue: 1.0, alpha: 1.0)

            let rearBody = SCNNode(geometry: SCNBox(width: 0.12, height: 0.13, length: 0.22, chamferRadius: 0.02))
            rearBody.position = SCNVector3(0, 0.01, 0.04)
            rearBody.geometry?.materials = [shellMat]
            weaponMeshGroup.addChildNode(rearBody)

            let core = SCNNode(geometry: SCNCylinder(radius: 0.042, height: 0.22))
            core.eulerAngles = SCNVector3(cylPitch, 0, 0)
            core.position = SCNVector3(0, 0.015, -0.14)
            core.geometry?.materials = [cyanCoreMat]
            weaponMeshGroup.addChildNode(core)

            for r in 0..<4 {
                let rib = SCNNode(geometry: SCNBox(width: 0.014, height: 0.014, length: 0.24, chamferRadius: 0.003))
                let ang = Float(r) * (Float.pi * 0.5) + 0.4
                let rx = cos(ang) * 0.048
                let ry = 0.015 + sin(ang) * 0.048
                rib.position = SCNVector3(rx, ry, -0.14)
                rib.geometry?.materials = [darkFrameMat]
                weaponMeshGroup.addChildNode(rib)
            }

            let ring = SCNNode(geometry: SCNTorus(ringRadius: 0.062, pipeRadius: 0.013))
            ring.eulerAngles = SCNVector3(cylPitch, 0, 0)
            ring.position = SCNVector3(0, 0.015, -0.26)
            ring.geometry?.materials = [darkFrameMat]
            weaponMeshGroup.addChildNode(ring)

            let prongOffsets: [(Float, Float, Float)] = [
                (0.0, 0.075, -0.35),
                (-0.065, -0.045, -0.35),
                (0.065, -0.045, -0.35)
            ]
            for (px, py, pz) in prongOffsets {
                let prongBase = SCNNode(geometry: SCNBox(width: 0.018, height: 0.018, length: 0.16, chamferRadius: 0.004))
                prongBase.position = SCNVector3(px, py, pz)
                prongBase.geometry?.materials = [shellMat]
                weaponMeshGroup.addChildNode(prongBase)

                let prongTip = SCNNode(geometry: SCNBox(width: 0.016, height: 0.016, length: 0.09, chamferRadius: 0.003))
                prongTip.position = SCNVector3(px * 0.72, py * 0.72, pz - 0.10)
                prongTip.geometry?.materials = [darkFrameMat]
                weaponMeshGroup.addChildNode(prongTip)
            }

        case .crowbar:
            let crimsonMat = SCNMaterial()
            crimsonMat.diffuse.contents = UIColor(red: 0.62, green: 0.11, blue: 0.10, alpha: 1.0)
            crimsonMat.roughness.contents = 0.35

            let steelMat = SCNMaterial()
            steelMat.diffuse.contents = UIColor(white: 0.55, alpha: 1.0)
            steelMat.metalness.contents = 0.88
            steelMat.roughness.contents = 0.20

            let shaft = SCNNode(geometry: SCNCylinder(radius: 0.017, height: 0.46))
            shaft.eulerAngles = SCNVector3(cylPitch - 0.14, 0, 0)
            shaft.position = SCNVector3(0, -0.01, -0.14)
            shaft.geometry?.materials = [crimsonMat]
            weaponMeshGroup.addChildNode(shaft)

            let rearClaw = SCNNode(geometry: SCNBox(width: 0.036, height: 0.022, length: 0.09, chamferRadius: 0.004))
            rearClaw.position = SCNVector3(0, 0.022, 0.09)
            rearClaw.eulerAngles = SCNVector3(-0.38, 0, 0)
            rearClaw.geometry?.materials = [steelMat]
            weaponMeshGroup.addChildNode(rearClaw)

            let hookCurve = SCNNode(geometry: SCNTorus(ringRadius: 0.048, pipeRadius: 0.016))
            hookCurve.position = SCNVector3(0, 0.035, -0.37)
            hookCurve.eulerAngles = SCNVector3(0, Float.pi * 0.5, 0)
            hookCurve.geometry?.materials = [steelMat]
            weaponMeshGroup.addChildNode(hookCurve)

            let hookTip = SCNNode(geometry: SCNBox(width: 0.036, height: 0.018, length: 0.085, chamferRadius: 0.003))
            hookTip.position = SCNVector3(0, 0.078, -0.41)
            hookTip.geometry?.materials = [steelMat]
            weaponMeshGroup.addChildNode(hookTip)

        case .pistol:
            let silverSlideMat = SCNMaterial()
            silverSlideMat.diffuse.contents = UIColor(white: 0.78, alpha: 1.0)
            silverSlideMat.metalness.contents = 0.80

            let darkFrameMat = SCNMaterial()
            darkFrameMat.diffuse.contents = UIColor(white: 0.16, alpha: 1.0)
            darkFrameMat.metalness.contents = 0.72

            let tritiumMat = SCNMaterial()
            tritiumMat.diffuse.contents = UIColor(red: 0.25, green: 1.0, blue: 0.35, alpha: 1.0)
            tritiumMat.emission.contents = UIColor(red: 0.15, green: 1.0, blue: 0.25, alpha: 1.0)

            let slide = SCNNode(geometry: SCNBox(width: 0.052, height: 0.062, length: 0.24, chamferRadius: 0.012))
            slide.position = SCNVector3(0, 0.032, -0.10)
            slide.geometry?.materials = [silverSlideMat]
            weaponMeshGroup.addChildNode(slide)

            let grip = SCNNode(geometry: SCNBox(width: 0.048, height: 0.14, length: 0.072, chamferRadius: 0.01))
            grip.position = SCNVector3(0, -0.045, 0.0)
            grip.eulerAngles = SCNVector3(-0.22, 0, 0)
            grip.geometry?.materials = [darkFrameMat]
            weaponMeshGroup.addChildNode(grip)

            let mag = SCNNode(geometry: SCNBox(width: 0.038, height: 0.12, length: 0.056, chamferRadius: 0.008))
            mag.position = SCNVector3(0, -0.11, 0.02)
            mag.eulerAngles = SCNVector3(-0.22, 0, 0)
            mag.geometry?.materials = [silverSlideMat]
            weaponMeshGroup.addChildNode(mag)
            magazineNode = mag

            for sx: Float in [-0.014, 0.014] {
                let rearDot = SCNNode(geometry: SCNBox(width: 0.007, height: 0.007, length: 0.008, chamferRadius: 0.001))
                rearDot.position = SCNVector3(sx, 0.066, 0.005)
                rearDot.geometry?.materials = [tritiumMat]
                weaponMeshGroup.addChildNode(rearDot)
            }

        case .shotgun:
            let bluedSteelMat = SCNMaterial()
            bluedSteelMat.diffuse.contents = UIColor(white: 0.22, alpha: 1.0)
            bluedSteelMat.metalness.contents = 0.85

            let walnutMat = SCNMaterial()
            walnutMat.diffuse.contents = UIColor(red: 0.46, green: 0.24, blue: 0.10, alpha: 1.0)

            let barrel = SCNNode(geometry: SCNCylinder(radius: 0.02, height: 0.56))
            barrel.eulerAngles = SCNVector3(cylPitch, 0, 0)
            barrel.position = SCNVector3(0, 0.036, -0.24)
            barrel.geometry?.materials = [bluedSteelMat]
            weaponMeshGroup.addChildNode(barrel)

            let forend = SCNNode(geometry: SCNCylinder(radius: 0.034, height: 0.16))
            forend.eulerAngles = SCNVector3(cylPitch, 0, 0)
            forend.position = SCNVector3(0, 0.012, -0.26)
            forend.geometry?.materials = [walnutMat]
            weaponMeshGroup.addChildNode(forend)

            let stock = SCNNode(geometry: SCNBox(width: 0.052, height: 0.095, length: 0.26, chamferRadius: 0.015))
            stock.position = SCNVector3(0, -0.015, 0.18)
            stock.eulerAngles = SCNVector3(-0.14, 0, 0)
            stock.geometry?.materials = [walnutMat]
            weaponMeshGroup.addChildNode(stock)

        case .machineGun:
            let heavyMetal = SCNMaterial()
            heavyMetal.diffuse.contents = UIColor(white: 0.22, alpha: 1.0)
            heavyMetal.metalness.contents = 0.88
            heavyMetal.roughness.contents = 0.24

            let drumMat = SCNMaterial()
            drumMat.diffuse.contents = UIColor(red: 0.22, green: 0.30, blue: 0.18, alpha: 1.0)
            drumMat.roughness.contents = 0.65

            let brassMat = SCNMaterial()
            brassMat.diffuse.contents = UIColor(red: 0.88, green: 0.68, blue: 0.22, alpha: 1.0)
            brassMat.metalness.contents = 0.85

            let mainRec = SCNNode(geometry: SCNBox(width: 0.088, height: 0.105, length: 0.36, chamferRadius: 0.015))
            mainRec.position = SCNVector3(0, 0.02, -0.10)
            mainRec.geometry?.materials = [heavyMetal]
            weaponMeshGroup.addChildNode(mainRec)

            let topRail = SCNNode(geometry: SCNBox(width: 0.036, height: 0.02, length: 0.28, chamferRadius: 0.004))
            topRail.position = SCNVector3(0, 0.082, -0.12)
            topRail.geometry?.materials = [heavyMetal]
            weaponMeshGroup.addChildNode(topRail)

            let carryHandle = SCNNode(geometry: SCNBox(width: 0.018, height: 0.045, length: 0.10, chamferRadius: 0.004))
            carryHandle.position = SCNVector3(-0.02, 0.11, -0.16)
            carryHandle.geometry?.materials = [heavyMetal]
            weaponMeshGroup.addChildNode(carryHandle)

            let longBarrel = SCNNode(geometry: SCNCylinder(radius: 0.024, height: 0.44))
            longBarrel.eulerAngles = SCNVector3(cylPitch, 0, 0)
            longBarrel.position = SCNVector3(0, 0.03, -0.36)
            longBarrel.geometry?.materials = [heavyMetal]
            weaponMeshGroup.addChildNode(longBarrel)

            let ammoDrum = SCNNode(geometry: SCNCylinder(radius: 0.072, height: 0.095))
            ammoDrum.position = SCNVector3(0, -0.07, -0.12)
            ammoDrum.geometry?.materials = [drumMat]
            weaponMeshGroup.addChildNode(ammoDrum)
            magazineNode = ammoDrum

            for r in 0..<5 {
                let roundNode = SCNNode(geometry: SCNCylinder(radius: 0.009, height: 0.055))
                roundNode.eulerAngles = SCNVector3(0, 0, Float.pi * 0.5)
                roundNode.position = SCNVector3(-0.04, -0.025 + Float(r) * 0.014, -0.12)
                roundNode.geometry?.materials = [brassMat]
                weaponMeshGroup.addChildNode(roundNode)
            }

        case .grenadeLauncher:
            let tubeMat = SCNMaterial()
            tubeMat.diffuse.contents = UIColor(red: 0.24, green: 0.28, blue: 0.21, alpha: 1.0)
            tubeMat.metalness.contents = 0.65

            let gripMat = SCNMaterial()
            gripMat.diffuse.contents = UIColor.darkGray

            let shellMat = SCNMaterial()
            shellMat.diffuse.contents = UIColor(red: 0.85, green: 0.65, blue: 0.15, alpha: 1.0)

            let tube = SCNNode(geometry: SCNCylinder(radius: 0.048, height: 0.44))
            tube.eulerAngles = SCNVector3(cylPitch, 0, 0)
            tube.position = SCNVector3(0, 0.025, -0.18)
            tube.geometry?.materials = [tubeMat]
            weaponMeshGroup.addChildNode(tube)

            let grenadeChamber = SCNNode(geometry: SCNCylinder(radius: 0.035, height: 0.11))
            grenadeChamber.eulerAngles = SCNVector3(cylPitch, 0, 0)
            grenadeChamber.position = SCNVector3(0, -0.045, -0.22)
            grenadeChamber.geometry?.materials = [shellMat]
            weaponMeshGroup.addChildNode(grenadeChamber)
            magazineNode = grenadeChamber

            let stock = SCNNode(geometry: SCNBox(width: 0.055, height: 0.09, length: 0.20, chamferRadius: 0.012))
            stock.position = SCNVector3(0, -0.01, 0.12)
            stock.geometry?.materials = [gripMat]
            weaponMeshGroup.addChildNode(stock)
        }

        refreshAmmoHUD()
    }

    // MARK: - Spawning Blocks, Platforms, NPCs, Weapons
    private func spawnEntity(_ item: SpawnItem, at pos: SCNVector3) {
        if item.isWeapon {
            if let emptyIdx = slots.firstIndex(where: { $0 == nil }) {
                slots[emptyIdx] = item
                selectedSlot = emptyIdx
            } else {
                slots[selectedSlot] = item
            }
            if ammoByWeapon[item] == nil && item.magSize > 0 {
                ammoByWeapon[item] = item.magSize
            }
            refreshSlotButtons()
            rebuildWeaponModel()
            return
        }

        if item.isNpc {
            let npcNode = buildNpcNode(type: item)
            let ny: Float = max(0.1, pos.y)
            npcNode.position = SCNVector3(pos.x, ny, pos.z)
            let npcHp: Float
            let speed: Float
            switch item {
            case .fastZombie:
                npcHp = 65
                speed = 4.2
            case .combineNpc:
                npcHp = 100
                speed = 2.6
            case .bomberNpc:
                npcHp = 55
                speed = 3.6
            case .zombie:
                npcHp = 85
                speed = 2.2
            default:
                npcHp = 65
                speed = 1.4
            }

            let body = SCNPhysicsBody(type: .dynamic, shape: SCNPhysicsShape(geometry: SCNBox(width: 0.65, height: 1.95, length: 0.65, chamferRadius: 0.1), options: nil))
            body.mass = 2.2
            body.angularVelocityFactor = SCNVector3(0, 0.5, 0)
            npcNode.physicsBody = body

            worldRoot.addChildNode(npcNode)
            let hostile = (item != .citizen)
            npcs.append(NpcData(node: npcNode, hp: npcHp, isHostile: hostile, moveSpeed: speed))
            return
        }

        let propNode = SCNNode()
        propNode.position = pos
        var hp: Float = 50
        var mass: CGFloat = 1.8

        switch item {
        case .woodPlatform:
            let woodMat = SCNMaterial()
            woodMat.diffuse.contents = UIColor(red: 0.58, green: 0.36, blue: 0.17, alpha: 1.0)
            woodMat.roughness.contents = 0.72
            let geo = SCNBox(width: 3.4, height: 0.26, length: 3.4, chamferRadius: 0.03)
            geo.materials = [woodMat]
            propNode.geometry = geo
            propNode.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
            hp = 90
            mass = 3.2

        case .woodPlank:
            let woodMat = SCNMaterial()
            woodMat.diffuse.contents = UIColor(red: 0.64, green: 0.40, blue: 0.18, alpha: 1.0)
            woodMat.roughness.contents = 0.72
            let geo = SCNBox(width: 3.0, height: 0.18, length: 0.65, chamferRadius: 0.02)
            geo.materials = [woodMat]
            propNode.geometry = geo
            propNode.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
            hp = 60
            mass = 1.6

        case .steelBeam:
            let beamMat = SCNMaterial()
            beamMat.diffuse.contents = UIColor(white: 0.42, alpha: 1.0)
            beamMat.metalness.contents = 0.85
            beamMat.roughness.contents = 0.28
            let geo = SCNBox(width: 3.6, height: 0.24, length: 0.28, chamferRadius: 0.02)
            geo.materials = [beamMat]
            propNode.geometry = geo
            propNode.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
            hp = 150
            mass = 3.8

        case .concreteSlab:
            let slabMat = SCNMaterial()
            slabMat.diffuse.contents = UIColor(white: 0.65, alpha: 1.0)
            slabMat.roughness.contents = 0.85
            let geo = SCNBox(width: 2.8, height: 0.28, length: 2.0, chamferRadius: 0.03)
            geo.materials = [slabMat]
            propNode.geometry = geo
            propNode.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
            hp = 140
            mass = 4.2

        case .cube:
            let geo = SCNBox(width: 1.0, height: 1.0, length: 1.0, chamferRadius: 0.04)
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor.systemBlue
            mat.roughness.contents = 0.42
            geo.materials = [mat]
            propNode.geometry = geo
            propNode.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)

        case .sphere:
            let geo = SCNSphere(radius: 0.55)
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor.systemTeal
            mat.roughness.contents = 0.25
            mat.metalness.contents = 0.35
            geo.materials = [mat]
            propNode.geometry = geo
            propNode.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)

        case .cylinder:
            let geo = SCNCylinder(radius: 0.45, height: 1.1)
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor.systemPurple
            mat.roughness.contents = 0.35
            geo.materials = [mat]
            propNode.geometry = geo
            propNode.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)

        case .cone:
            let geo = SCNCone(topRadius: 0.02, bottomRadius: 0.55, height: 1.1)
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor.systemOrange
            mat.roughness.contents = 0.45
            geo.materials = [mat]
            propNode.geometry = geo
            propNode.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)

        case .torus:
            let geo = SCNTorus(ringRadius: 0.55, pipeRadius: 0.18)
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor.systemPink
            mat.roughness.contents = 0.30
            geo.materials = [mat]
            propNode.geometry = geo
            propNode.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
            mass = 1.2

        case .capsule:
            let geo = SCNCapsule(capRadius: 0.35, height: 1.25)
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor.systemIndigo
            mat.roughness.contents = 0.35
            geo.materials = [mat]
            propNode.geometry = geo
            propNode.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
            mass = 1.5

        case .pipe:
            let geo = SCNCylinder(radius: 0.22, height: 2.2)
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor(white: 0.58, alpha: 1.0)
            mat.metalness.contents = 0.85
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
            let geo = SCNBox(width: 1.15, height: 1.15, length: 1.15, chamferRadius: 0.03)
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor(white: 0.42, alpha: 1.0)
            mat.metalness.contents = 0.88
            geo.materials = [mat]
            propNode.geometry = geo
            propNode.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
            hp = 120
            mass = 4.5

        case .glassBlock:
            let geo = SCNBox(width: 1.1, height: 1.1, length: 1.1, chamferRadius: 0.03)
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor(red: 0.65, green: 0.90, blue: 1.0, alpha: 0.42)
            mat.transparency = 0.42
            geo.materials = [mat]
            propNode.geometry = geo
            propNode.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
            hp = 10
            mass = 1.1

        case .crate:
            let geo = SCNBox(width: 1.1, height: 1.1, length: 1.1, chamferRadius: 0.025)
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor(red: 0.66, green: 0.43, blue: 0.20, alpha: 1.0)
            geo.materials = [mat]
            propNode.geometry = geo
            propNode.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
            hp = 25
            mass = 1.4

        case .largeCrate:
            let geo = SCNBox(width: 1.8, height: 1.8, length: 1.8, chamferRadius: 0.035)
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor(red: 0.54, green: 0.34, blue: 0.15, alpha: 1.0)
            geo.materials = [mat]
            propNode.geometry = geo
            propNode.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
            hp = 55
            mass = 3.6

        case .containerBox:
            let geo = SCNBox(width: 2.6, height: 1.4, length: 1.3, chamferRadius: 0.03)
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor(red: 0.22, green: 0.42, blue: 0.64, alpha: 1.0)
            mat.metalness.contents = 0.55
            geo.materials = [mat]
            propNode.geometry = geo
            propNode.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
            hp = 130
            mass = 4.8

        case .barrel:
            let geo = SCNCylinder(radius: 0.48, height: 1.25)
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor.systemRed
            mat.metalness.contents = 0.45
            geo.materials = [mat]
            propNode.geometry = geo
            propNode.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
            hp = 20
            mass = 2.5

        case .toxicBarrel:
            let geo = SCNCylinder(radius: 0.48, height: 1.25)
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor(red: 0.45, green: 0.88, blue: 0.15, alpha: 1.0)
            mat.metalness.contents = 0.45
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
        worldRoot.addChildNode(propNode)
        props.append(PropData(node: propNode, kind: item, hp: hp))
    }

    private func buildNpcNode(type: SpawnItem) -> SCNNode {
        let root = SCNNode()
        root.name = "npc"

        let shirtColor: UIColor
        switch type {
        case .zombie: shirtColor = UIColor(red: 0.34, green: 0.48, blue: 0.28, alpha: 1.0)
        case .fastZombie: shirtColor = UIColor(red: 0.52, green: 0.20, blue: 0.20, alpha: 1.0)
        case .armedNpc: shirtColor = UIColor(red: 0.22, green: 0.30, blue: 0.52, alpha: 1.0)
        case .combineNpc: shirtColor = UIColor(red: 0.14, green: 0.18, blue: 0.25, alpha: 1.0)
        case .bomberNpc: shirtColor = UIColor(red: 0.82, green: 0.40, blue: 0.10, alpha: 1.0)
        default: shirtColor = UIColor.systemYellow
        }

        let headColor: UIColor
        switch type {
        case .zombie, .fastZombie:
            headColor = UIColor(red: 0.55, green: 0.72, blue: 0.45, alpha: 1.0)
        case .combineNpc:
            headColor = UIColor(red: 0.20, green: 0.25, blue: 0.32, alpha: 1.0)
        default:
            headColor = UIColor(red: 0.92, green: 0.74, blue: 0.58, alpha: 1.0)
        }

        let bodyMat = SCNMaterial()
        bodyMat.diffuse.contents = shirtColor
        let headMat = SCNMaterial()
        headMat.diffuse.contents = headColor
        let legMat = SCNMaterial()
        legMat.diffuse.contents = UIColor.darkGray

        let torso = SCNNode(geometry: SCNBox(width: 0.58, height: 0.76, length: 0.32, chamferRadius: 0.05))
        torso.position = SCNVector3(0, 1.15, 0)
        torso.geometry?.materials = [bodyMat]
        root.addChildNode(torso)

        let head = SCNNode(geometry: SCNBox(width: 0.42, height: 0.42, length: 0.42, chamferRadius: 0.07))
        head.position = SCNVector3(0, 1.76, 0)
        head.geometry?.materials = [headMat]
        root.addChildNode(head)

        let visorMat = SCNMaterial()
        visorMat.diffuse.contents = (type == .combineNpc) ? UIColor.systemRed : UIColor.black
        if type == .combineNpc {
            visorMat.emission.contents = UIColor.systemRed
        }
        let visor = SCNNode(geometry: SCNBox(width: 0.30, height: 0.08, length: 0.04, chamferRadius: 0.01))
        visor.position = SCNVector3(0, 1.78, 0.21)
        visor.geometry?.materials = [visorMat]
        root.addChildNode(visor)

        let armGeo = SCNBox(width: 0.16, height: 0.64, length: 0.16, chamferRadius: 0.03)
        armGeo.materials = [bodyMat]
        let leftArm = SCNNode(geometry: armGeo)
        leftArm.position = SCNVector3(-0.38, 1.16, 0)
        root.addChildNode(leftArm)

        let rightArm = SCNNode(geometry: armGeo)
        rightArm.position = SCNVector3(0.38, 1.16, 0)
        root.addChildNode(rightArm)

        let legGeo = SCNBox(width: 0.2, height: 0.78, length: 0.22, chamferRadius: 0.025)
        legGeo.materials = [legMat]

        let leftLeg = SCNNode(geometry: legGeo)
        leftLeg.name = "leftLeg"
        leftLeg.position = SCNVector3(-0.15, 0.39, 0)
        root.addChildNode(leftLeg)

        let rightLeg = SCNNode(geometry: legGeo)
        rightLeg.name = "rightLeg"
        rightLeg.position = SCNVector3(0.15, 0.39, 0)
        root.addChildNode(rightLeg)

        if type == .armedNpc || type == .combineNpc {
            let gunMat = SCNMaterial()
            gunMat.diffuse.contents = UIColor.black
            gunMat.metalness.contents = 0.8
            let rifle = SCNNode(geometry: SCNBox(width: 0.08, height: 0.1, length: 0.55, chamferRadius: 0.01))
            rifle.position = SCNVector3(0.38, 1.12, 0.32)
            rifle.geometry?.materials = [gunMat]
            root.addChildNode(rifle)
        }

        return root
    }

    // MARK: - Vector & Collision Helpers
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

    private func supportFloorHeight(at x: Float, z: Float, currentFeetY: Float) -> Float {
        var highest: Float = 0.0

        let probeStart = SCNVector3(x, currentFeetY + 0.85, z)
        let probeEnd = SCNVector3(x, -2.0, z)
        let hits = worldRoot.hitTestWithSegment(from: probeStart, to: probeEnd, options: nil)
        for h in hits {
            if h.node === cameraNode || h.node.parent === weaponRoot { continue }
            if h.node.name == "prop" || h.node.name == "npc" { continue }
            let hitY = h.worldCoordinates.y
            if hitY <= currentFeetY + 0.85 && hitY > highest {
                highest = hitY
            }
        }

        for p in props {
            if p.node === heldNode { continue }
            let pPos = p.node.presentation.worldPosition
            let minB = p.node.presentation.boundingBox.min
            let maxB = p.node.presentation.boundingBox.max
            let halfW = max(0.45, (maxB.x - minB.x) * 0.5)
            let halfD = max(0.45, (maxB.z - minB.z) * 0.5)
            let topY = pPos.y + maxB.y

            if abs(x - pPos.x) <= halfW && abs(z - pPos.z) <= halfD {
                if topY <= currentFeetY + 0.85 && topY > highest {
                    highest = topY
                }
            }
        }

        return highest
    }

    private func isBlockedHorizontal(nextX: Float, nextZ: Float, feetY: Float) -> Bool {
        let wallLimitX: Float = 36.8
        let wallLimitZMin: Float = -24.8
        let wallLimitZMax: Float = 42.0
        if abs(nextX) > wallLimitX || nextZ < wallLimitZMin || nextZ > wallLimitZMax {
            return true
        }

        let checkHeights: [Float] = [feetY + 0.35, feetY + 0.95, feetY + 1.45]
        for hy in checkHeights {
            let origin = SCNVector3(playerPos.x, hy, playerPos.z)
            let target = SCNVector3(nextX, hy, nextZ)
            let hits = worldRoot.hitTestWithSegment(from: origin, to: target, options: nil)
            for h in hits {
                if h.node === cameraNode || h.node.parent === weaponRoot { continue }
                if h.node.name == "npc" { continue }
                if h.node.name == "prop" {
                    let pTop = h.node.presentation.worldPosition.y + h.node.presentation.boundingBox.max.y
                    if pTop - feetY > 0.65 {
                        return true
                    }
                } else if h.worldCoordinates.y > feetY + 0.45 {
                    return true
                }
            }
        }
        return false
    }

    // MARK: - Player Actions: Jump, Dash, Reload, Inspect Anim, Freeze, Physgun, Weapons
    @objc private func triggerJump() {
        guard !isPausedGame && !isInMainMenu && !isEditingControls else { return }
        let curFeetY = playerPos.y - playerEyeHeight
        let floorY = supportFloorHeight(at: playerPos.x, z: playerPos.z, currentFeetY: curFeetY)
        if abs(curFeetY - floorY) < 0.30 || playerVelY == 0 {
            playerVelY = 7.4
        }
    }

    @objc private func triggerDash() {
        guard !isPausedGame && !isInMainMenu && !isEditingControls else { return }
        let fX: Float = sin(yaw)
        let fZ: Float = -cos(yaw)
        let rX: Float = cos(yaw)
        let rZ: Float = sin(yaw)
        let inX = Float(moveInput.x)
        let inY = Float(-moveInput.y)
        var dx = fX * inY + rX * inX
        var dz = fZ * inY + rZ * inX
        let mag = sqrt(dx * dx + dz * dz)
        if mag < 0.05 {
            dx = fX
            dz = fZ
        } else {
            dx /= mag
            dz /= mag
        }
        dashDirX = dx
        dashDirZ = dz
        dashTimer = 0.20
    }

    @objc private func triggerReload() {
        guard !isPausedGame && !isInMainMenu && !isEditingControls else { return }
        let active = slots[selectedSlot] ?? .physgun
        guard active.magSize > 0 else { return }
        let current = ammoByWeapon[active] ?? 0
        if current < active.magSize && reloadTimer <= 0 {
            reloadTimer = reloadDuration
            inspectTimer = 0
            refreshAmmoHUD()
        }
    }

    @objc private func triggerWeaponInspectAnimation() {
        guard !isPausedGame && !isInMainMenu && !isEditingControls else { return }
        inspectTimer = inspectDuration
    }

    @objc private func triggerFreezeToggle() {
        guard !isPausedGame && !isInMainMenu && !isEditingControls else { return }

        if let node = heldNode {
            if heldIsNpc {
                if let idx = npcs.firstIndex(where: { $0.node === node }) {
                    let nextFrozen = !npcs[idx].frozen
                    npcs[idx].frozen = nextFrozen
                    node.physicsBody?.isAffectedByGravity = !nextFrozen
                    node.physicsBody?.velocity = SCNVector3Zero
                    node.physicsBody?.angularVelocity = SCNVector4Zero
                }
            } else {
                if let idx = props.firstIndex(where: { $0.node === node }) {
                    let nextFrozen = !props[idx].frozen
                    props[idx].frozen = nextFrozen
                    node.physicsBody?.isAffectedByGravity = !nextFrozen
                    node.physicsBody?.velocity = SCNVector3Zero
                    node.physicsBody?.angularVelocity = SCNVector4Zero
                }
            }
            return
        }

        let origin = cameraNode.presentation.worldPosition
        let forward = vecNorm(cameraNode.presentation.worldFront)
        let end = SCNVector3(origin.x + forward.x * 16.0, origin.y + forward.y * 16.0, origin.z + forward.z * 16.0)
        if let hit = scene.rootNode.hitTestWithSegment(from: origin, to: end, options: nil).first {
            if let pNode = findPropRoot(from: hit.node), let pIdx = props.firstIndex(where: { $0.node === pNode }) {
                let nextFrozen = !props[pIdx].frozen
                props[pIdx].frozen = nextFrozen
                pNode.physicsBody?.isAffectedByGravity = !nextFrozen
                pNode.physicsBody?.velocity = SCNVector3Zero
                pNode.physicsBody?.angularVelocity = SCNVector4Zero
            } else if let nNode = findNpcRoot(from: hit.node), let nIdx = npcs.firstIndex(where: { $0.node === nNode }) {
                let nextFrozen = !npcs[nIdx].frozen
                npcs[nIdx].frozen = nextFrozen
                nNode.physicsBody?.isAffectedByGravity = !nextFrozen
                nNode.physicsBody?.velocity = SCNVector3Zero
                nNode.physicsBody?.angularVelocity = SCNVector4Zero
            }
        }
    }

    @objc private func triggerPhysgunButton() {
        guard !isPausedGame && !isInMainMenu && !isEditingControls else { return }
        if let idx = slots.firstIndex(where: { $0 == .physgun }) {
            selectedSlot = idx
        } else {
            slots[selectedSlot] = .physgun
        }
        refreshSlotButtons()
        rebuildWeaponModel()
        togglePhysgunBeamGrab()
    }

    private func togglePhysgunBeamGrab() {
        weaponSwingProgress = 0.65
        weaponRecoil = 0.55

        if let currentHeld = heldNode {
            if heldIsNpc {
                let isFrozen = npcs.first(where: { $0.node === currentHeld })?.frozen ?? false
                currentHeld.physicsBody?.isAffectedByGravity = !isFrozen
            } else {
                let isFrozen = props.first(where: { $0.node === currentHeld })?.frozen ?? false
                currentHeld.physicsBody?.isAffectedByGravity = !isFrozen
            }
            heldNode = nil
            heldIsNpc = false
            removePhysBeam()
            return
        }

        let origin = cameraNode.presentation.worldPosition
        let forward = vecNorm(cameraNode.presentation.worldFront)
        let end = SCNVector3(origin.x + forward.x * 18.0, origin.y + forward.y * 18.0, origin.z + forward.z * 18.0)

        if let hit = scene.rootNode.hitTestWithSegment(from: origin, to: end, options: nil).first {
            if let propNode = findPropRoot(from: hit.node) {
                heldNode = propNode
                heldIsNpc = false
                let d: Float = vecDist(origin, propNode.presentation.worldPosition)
                heldDistance = max(2.2, min(9.0, d))
                propNode.physicsBody?.velocity = SCNVector3Zero
                propNode.physicsBody?.angularVelocity = SCNVector4Zero
                propNode.physicsBody?.isAffectedByGravity = false
            } else if let npcNode = findNpcRoot(from: hit.node) {
                heldNode = npcNode
                heldIsNpc = true
                let d: Float = vecDist(origin, npcNode.presentation.worldPosition)
                heldDistance = max(2.5, min(9.0, d))
                npcNode.physicsBody?.velocity = SCNVector3Zero
                npcNode.physicsBody?.angularVelocity = SCNVector4Zero
                npcNode.physicsBody?.isAffectedByGravity = false
            }
        }
    }

    @objc private func triggerPrimaryAction() {
        guard !isPausedGame && !isInMainMenu && !isEditingControls else { return }
        let active = slots[selectedSlot] ?? .physgun

        if active == .physgun {
            togglePhysgunBeamGrab()
            return
        }

        if reloadTimer > 0 { return }
        if fireCooldown > 0 { return }

        inspectTimer = 0
        let origin = cameraNode.presentation.worldPosition
        let forward = vecNorm(cameraNode.presentation.worldFront)
        let muzzleWorld = muzzleFlashNode.presentation.worldPosition

        if active == .crowbar {
            fireCooldown = 0.28
            weaponSwingProgress = 1.0
            weaponRecoil = 0.75
            let end = SCNVector3(origin.x + forward.x * 3.4, origin.y + forward.y * 3.4, origin.z + forward.z * 3.4)
            if let hit = scene.rootNode.hitTestWithSegment(from: origin, to: end, options: nil).first {
                applyHit(atNode: hit.node, impulseDir: forward, force: 10.0, damage: 35)
            }
            return
        }

        if active.magSize > 0 {
            let curAmmo = ammoByWeapon[active] ?? 0
            if curAmmo <= 0 {
                reloadTimer = reloadDuration
                refreshAmmoHUD()
                return
            }
            ammoByWeapon[active] = curAmmo - 1
            refreshAmmoHUD()
            if (ammoByWeapon[active] ?? 0) <= 0 {
                reloadTimer = reloadDuration
            }
        }

        weaponSwingProgress = 0.85
        weaponRecoil = 1.0
        muzzleFlashTimer = 0.06
        muzzleFlashNode.isHidden = false

        if active == .grenadeLauncher {
            fireCooldown = 0.55
            spawnGrenadeProjectile(from: muzzleWorld, dir: forward)
            return
        }

        let pellets: Int
        let spread: Float
        let force: Float
        let dmg: Float
        let bulletSpeed: Float

        switch active {
        case .shotgun:
            fireCooldown = 0.50
            pellets = 6
            spread = 0.07
            force = 11.5
            dmg = 22.0
            bulletSpeed = 75.0
        case .machineGun:
            fireCooldown = 0.10
            pellets = 1
            spread = 0.025
            force = 6.0
            dmg = 18.0
            bulletSpeed = 95.0
        case .pistol:
            fireCooldown = 0.22
            pellets = 1
            spread = 0.008
            force = 6.8
            dmg = 28.0
            bulletSpeed = 88.0
        case .grenadeLauncher:
            fireCooldown = 0.55
            pellets = 0
            spread = 0
            force = 0
            dmg = 0
            bulletSpeed = 0
        case .physgun, .crowbar:
            return
        default:
            fireCooldown = 0.22
            pellets = 1
            spread = 0.01
            force = 6.5
            dmg = 25.0
            bulletSpeed = 85.0
        }

        guard pellets > 0 else { return }
        for _ in 0..<pellets {
            let dx: Float = forward.x + Float.random(in: -spread...spread)
            let dy: Float = forward.y + Float.random(in: -spread...spread)
            let dz: Float = forward.z + Float.random(in: -spread...spread)
            let dir = vecNorm(SCNVector3(dx, dy, dz))
            spawnVisibleBullet(from: muzzleWorld, dir: dir, speed: bulletSpeed, force: force, damage: dmg)
        }
    }

    private func spawnVisibleBullet(from startPos: SCNVector3, dir: SCNVector3, speed: Float, force: Float, damage: Float) {
        let bGeo = SCNCylinder(radius: 0.022, height: 0.75)
        let bMat = SCNMaterial()
        bMat.diffuse.contents = UIColor(red: 1.0, green: 0.86, blue: 0.25, alpha: 1.0)
        bMat.emission.contents = UIColor(red: 1.0, green: 0.72, blue: 0.15, alpha: 1.0)
        bGeo.materials = [bMat]

        let bNode = SCNNode(geometry: bGeo)
        bNode.position = startPos

        let ax: Float = -dir.z
        let ay: Float = 0
        let az: Float = dir.x
        let angle: Float = acos(max(-1.0, min(1.0, dir.y)))
        let axLen: Float = sqrt(ax * ax + ay * ay + az * az)
        if axLen > 0.0001 {
            bNode.rotation = SCNVector4(ax / axLen, ay / axLen, az / axLen, angle)
        }

        worldRoot.addChildNode(bNode)
        let vel = SCNVector3(dir.x * speed, dir.y * speed, dir.z * speed)
        bullets.append(BulletProj(node: bNode, vel: vel, life: 1.2, damage: damage, force: force))
    }

    private func spawnGrenadeProjectile(from origin: SCNVector3, dir: SCNVector3) {
        let gGeo = SCNSphere(radius: 0.15)
        let gMat = SCNMaterial()
        gMat.diffuse.contents = UIColor.systemGreen
        gMat.emission.contents = UIColor(red: 0.25, green: 1.0, blue: 0.25, alpha: 0.7)
        gGeo.materials = [gMat]

        let gNode = SCNNode(geometry: gGeo)
        let startPos = SCNVector3(origin.x + dir.x * 0.4, origin.y + dir.y * 0.4, origin.z + dir.z * 0.4)
        gNode.position = startPos
        let body = SCNPhysicsBody(type: .dynamic, shape: nil)
        body.mass = 0.8
        body.velocity = SCNVector3(dir.x * 26.0, dir.y * 26.0 + 4.0, dir.z * 26.0)
        gNode.physicsBody = body
        worldRoot.addChildNode(gNode)
        grenades.append(GrenadeProj(node: gNode, life: 2.0))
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
            if !props[pIdx].frozen {
                propNode.physicsBody?.applyForce(SCNVector3(impulseDir.x * force, impulseDir.y * force + 2.0, impulseDir.z * force), asImpulse: true)
            }

            if props[pIdx].hp <= 0 {
                let kind = props[pIdx].kind
                let pos = propNode.presentation.worldPosition
                if heldNode === propNode {
                    heldNode = nil
                    removePhysBeam()
                }
                propNode.removeFromParentNode()
                props.remove(at: pIdx)

                if kind == .barrel || kind == .toxicBarrel {
                    triggerEpicExplosion(at: pos)
                } else if kind == .crate || kind == .largeCrate || kind == .glassBlock || kind == .woodPlank || kind == .woodPlatform {
                    spawnCrateDebris(at: pos)
                }
            }
            return
        }

        if let npcNode = findNpcRoot(from: node), let nIdx = npcs.firstIndex(where: { $0.node === npcNode }) {
            npcs[nIdx].hp -= damage
            if !npcs[nIdx].frozen {
                npcNode.physicsBody?.applyForce(SCNVector3(impulseDir.x * force * 0.7, 2.5, impulseDir.z * force * 0.7), asImpulse: true)
            }
            if npcs[nIdx].hp <= 0 {
                if heldNode === npcNode {
                    heldNode = nil
                    removePhysBeam()
                }
                npcNode.removeFromParentNode()
                npcs.remove(at: nIdx)
            }
        }
    }

    private func triggerEpicExplosion(at center: SCNVector3) {
        let coreGeo = SCNSphere(radius: 1.6)
        let coreMat = SCNMaterial()
        coreMat.diffuse.contents = UIColor.yellow
        coreMat.emission.contents = UIColor(red: 1.0, green: 0.55, blue: 0.05, alpha: 1.0)
        coreMat.transparency = 0.92
        coreGeo.materials = [coreMat]
        let coreBall = SCNNode(geometry: coreGeo)
        coreBall.position = center
        worldRoot.addChildNode(coreBall)

        let ringGeo = SCNTorus(ringRadius: 1.2, pipeRadius: 0.22)
        let ringMat = SCNMaterial()
        ringMat.diffuse.contents = UIColor.orange
        ringMat.emission.contents = UIColor.red
        ringMat.transparency = 0.80
        ringGeo.materials = [ringMat]
        let ringNode = SCNNode(geometry: ringGeo)
        ringNode.position = center
        ringNode.eulerAngles = SCNVector3(Float.pi * 0.5, 0, 0)
        worldRoot.addChildNode(ringNode)

        let emberMat = SCNMaterial()
        emberMat.diffuse.contents = UIColor(red: 0.22, green: 0.14, blue: 0.10, alpha: 1.0)
        emberMat.emission.contents = UIColor(red: 1.0, green: 0.4, blue: 0.05, alpha: 0.7)
        for _ in 0..<14 {
            let chunk = SCNNode(geometry: SCNBox(width: 0.28, height: 0.22, length: 0.28, chamferRadius: 0.03))
            chunk.geometry?.materials = [emberMat]
            chunk.position = SCNVector3(
                center.x + Float.random(in: -0.6...0.6),
                center.y + Float.random(in: 0.2...1.0),
                center.z + Float.random(in: -0.6...0.6)
            )
            chunk.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
            chunk.physicsBody?.applyForce(
                SCNVector3(Float.random(in: -14...14), Float.random(in: 8...18), Float.random(in: -14...14)),
                asImpulse: true
            )
            worldRoot.addChildNode(chunk)
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.8) {
                chunk.removeFromParentNode()
            }
        }

        for p in props {
            if p.frozen { continue }
            let pPos = p.node.presentation.worldPosition
            let dist: Float = vecDist(center, pPos)
            if dist < 11.0 && dist > 0.01 {
                let dir = vecNorm(SCNVector3(pPos.x - center.x, pPos.y - center.y, pPos.z - center.z))
                p.node.physicsBody?.applyForce(SCNVector3(dir.x * 32.0, 14.0, dir.z * 32.0), asImpulse: true)
            }
        }

        for i in stride(from: npcs.count - 1, through: 0, by: -1) {
            let nPos = npcs[i].node.presentation.worldPosition
            if vecDist(center, nPos) < 9.5 {
                if heldNode === npcs[i].node {
                    heldNode = nil
                    removePhysBeam()
                }
                npcs[i].node.removeFromParentNode()
                npcs.remove(at: i)
            }
        }

        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.42
        coreBall.scale = SCNVector3(3.4, 3.4, 3.4)
        coreBall.opacity = 0.0
        ringNode.scale = SCNVector3(5.5, 5.5, 2.0)
        ringNode.opacity = 0.0
        SCNTransaction.completionBlock = {
            coreBall.removeFromParentNode()
            ringNode.removeFromParentNode()
        }
        SCNTransaction.commit()
    }

    private func spawnCrateDebris(at center: SCNVector3) {
        let woodMat = SCNMaterial()
        woodMat.diffuse.contents = UIColor(red: 0.66, green: 0.43, blue: 0.20, alpha: 1.0)
        for _ in 0..<6 {
            let splinter = SCNNode(geometry: SCNBox(width: 0.25, height: 0.12, length: 0.55, chamferRadius: 0.01))
            splinter.geometry?.materials = [woodMat]
            splinter.position = SCNVector3(center.x + Float.random(in: -0.4...0.4), center.y + Float.random(in: 0.2...0.8), center.z + Float.random(in: -0.4...0.4))
            splinter.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
            splinter.physicsBody?.applyForce(SCNVector3(Float.random(in: -6...6), Float.random(in: 4...9), Float.random(in: -6...6)), asImpulse: true)
            worldRoot.addChildNode(splinter)
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                splinter.removeFromParentNode()
            }
        }
    }

    // MARK: - Animated Physgun Beam Starting From Gun Muzzle
    private func updatePhysBeam(to targetPos: SCNVector3) {
        removePhysBeam()
        let start = physMuzzleNode.presentation.worldPosition
        let dx: Float = targetPos.x - start.x
        let dy: Float = targetPos.y - start.y
        let dz: Float = targetPos.z - start.z
        let len: Float = sqrt(dx * dx + dy * dy + dz * dz)
        guard len > 0.05 else { return }

        let group = SCNNode()
        group.position = SCNVector3((start.x + targetPos.x) * 0.5, (start.y + targetPos.y) * 0.5, (start.z + targetPos.z) * 0.5)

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
            group.rotation = SCNVector4(ax / axLen, ay / axLen, az / axLen, angle)
        }

        let pulse: CGFloat = CGFloat(0.85 + 0.35 * sin(beamPulseTime * 16.0))

        let outerGeo = SCNCylinder(radius: 0.042 * pulse, height: CGFloat(len))
        let outerMat = SCNMaterial()
        outerMat.diffuse.contents = UIColor(red: 0.15, green: 0.85, blue: 1.0, alpha: 0.45)
        outerMat.emission.contents = UIColor(red: 0.08, green: 0.78, blue: 1.0, alpha: 0.75)
        outerMat.transparency = 0.45
        outerGeo.materials = [outerMat]
        group.addChildNode(SCNNode(geometry: outerGeo))

        let innerGeo = SCNCylinder(radius: 0.014, height: CGFloat(len))
        let innerMat = SCNMaterial()
        innerMat.diffuse.contents = UIColor.white
        innerMat.emission.contents = UIColor(red: 0.65, green: 0.98, blue: 1.0, alpha: 1.0)
        innerGeo.materials = [innerMat]
        group.addChildNode(SCNNode(geometry: innerGeo))

        let ringMat = SCNMaterial()
        ringMat.diffuse.contents = UIColor.cyan
        ringMat.emission.contents = UIColor(red: 0.2, green: 0.95, blue: 1.0, alpha: 1.0)

        for r in 0..<4 {
            let phase = fmod(beamPulseTime * 1.4 + Float(r) * 0.25, 1.0)
            let localY: Float = (-len * 0.5) + phase * len
            let ringGeo = SCNTorus(ringRadius: 0.055, pipeRadius: 0.008)
            ringGeo.materials = [ringMat]
            let ringNode = SCNNode(geometry: ringGeo)
            ringNode.position = SCNVector3(0, localY, 0)
            group.addChildNode(ringNode)
        }

        let orbGeo = SCNSphere(radius: 0.22)
        let orbMat = SCNMaterial()
        orbMat.diffuse.contents = UIColor(red: 0.2, green: 0.92, blue: 1.0, alpha: 0.35)
        orbMat.emission.contents = UIColor(red: 0.1, green: 0.85, blue: 1.0, alpha: 0.8)
        orbMat.transparency = 0.35
        orbGeo.materials = [orbMat]
        let orbNode = SCNNode(geometry: orbGeo)
        orbNode.position = SCNVector3(0, len * 0.5, 0)
        group.addChildNode(orbNode)

        worldRoot.addChildNode(group)
        physBeamGroup = group
    }

    private func removePhysBeam() {
        physBeamGroup?.removeFromParentNode()
        physBeamGroup = nil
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

        if isPausedGame || isInMainMenu || isEditingControls { return }

        DispatchQueue.main.async { [weak self] in
            self?.stepSimulation(dt: dt)
        }
    }

    private func stepSimulation(dt: Float) {
        beamPulseTime += dt
        fireCooldown = max(0, fireCooldown - dt)

        if muzzleFlashTimer > 0 {
            muzzleFlashTimer = max(0, muzzleFlashTimer - dt)
            if muzzleFlashTimer == 0 {
                muzzleFlashNode.isHidden = true
            }
        }

        if reloadTimer > 0 {
            reloadTimer = max(0, reloadTimer - dt)
            let progress: Float = 1.0 - (reloadTimer / reloadDuration)
            let dropOffset: Float = sin(progress * Float.pi) * 0.14
            magazineNode?.position.y = -0.07 - dropOffset
            if reloadTimer == 0 {
                magazineNode?.position.y = -0.07
                let active = slots[selectedSlot] ?? .physgun
                if active.magSize > 0 {
                    ammoByWeapon[active] = active.magSize
                }
            }
            refreshAmmoHUD()
        }

        if inspectTimer > 0 {
            inspectTimer = max(0, inspectTimer - dt)
        }

        for i in stride(from: bullets.count - 1, through: 0, by: -1) {
            bullets[i].life -= dt
            let curPos = bullets[i].node.position
            let stepX = bullets[i].vel.x * dt
            let stepY = bullets[i].vel.y * dt
            let stepZ = bullets[i].vel.z * dt
            let nextPos = SCNVector3(curPos.x + stepX, curPos.y + stepY, curPos.z + stepZ)

            var hitSomething = false
            let bHits = worldRoot.hitTestWithSegment(from: curPos, to: nextPos, options: nil)
            if let hit = bHits.first(where: { $0.node !== cameraNode && $0.node.parent !== weaponRoot }) {
                let dir = vecNorm(bullets[i].vel)
                applyHit(atNode: hit.node, impulseDir: dir, force: bullets[i].force, damage: bullets[i].damage)
                hitSomething = true
            }

            bullets[i].node.position = nextPos
            if hitSomething || bullets[i].life <= 0 || nextPos.y <= 0.02 {
                bullets[i].node.removeFromParentNode()
                bullets.remove(at: i)
            }
        }

        for i in stride(from: grenades.count - 1, through: 0, by: -1) {
            grenades[i].life -= dt
            let gPos = grenades[i].node.presentation.worldPosition
            if grenades[i].life <= 0 || gPos.y <= 0.2 {
                grenades[i].node.removeFromParentNode()
                grenades.remove(at: i)
                triggerEpicExplosion(at: gPos)
            }
        }

        let fX: Float = sin(yaw)
        let fZ: Float = -cos(yaw)
        let rX: Float = cos(yaw)
        let rZ: Float = sin(yaw)

        let moveX: Float
        let moveZ: Float
        if dashTimer > 0 {
            dashTimer = max(0, dashTimer - dt)
            moveX = dashDirX * 19.0
            moveZ = dashDirZ * 19.0
        } else {
            let speed: Float = 6.5
            let inX = Float(moveInput.x)
            let inY = Float(-moveInput.y)
            moveX = (fX * inY + rX * inX) * speed
            moveZ = (fZ * inY + rZ * inX) * speed
        }

        let moveMag: Float = sqrt(moveX * moveX + moveZ * moveZ)
        if moveMag > 0.05 {
            walkBobPhase += dt * 11.0
        } else {
            walkBobPhase = 0
        }

        let curFeetY = playerPos.y - playerEyeHeight
        let tryX = playerPos.x + moveX * dt
        let tryZ = playerPos.z + moveZ * dt

        if !isBlockedHorizontal(nextX: tryX, nextZ: playerPos.z, feetY: curFeetY) {
            playerPos.x = tryX
        }
        if !isBlockedHorizontal(nextX: playerPos.x, nextZ: tryZ, feetY: curFeetY) {
            playerPos.z = tryZ
        }

        let floorY = supportFloorHeight(at: playerPos.x, z: playerPos.z, currentFeetY: curFeetY)
        playerVelY -= 16.0 * dt
        var nextFeetY = curFeetY + playerVelY * dt
        if nextFeetY <= floorY {
            nextFeetY = floorY
            playerVelY = 0
        }
        playerPos.y = nextFeetY + playerEyeHeight

        let bobY: Float = (dashTimer > 0) ? 0 : sin(walkBobPhase) * 0.045
        cameraNode.position = SCNVector3(playerPos.x, playerPos.y + bobY, playerPos.z)
        cameraNode.eulerAngles = SCNVector3(pitch, yaw, 0)

        weaponRecoil = max(0, weaponRecoil - dt * 6.5)
        weaponSwingProgress = max(0, weaponSwingProgress - dt * 5.0)

        let swingAngle: Float = -sin(weaponSwingProgress * Float.pi) * 0.85
        let recoilZ: Float = weaponRecoil * 0.11
        let halfBob: Float = walkBobPhase * 0.5
        let bobX: Float = cos(halfBob) * 0.015
        let bobWeaponY: Float = abs(sin(halfBob)) * 0.015

        var inspectYaw: Float = 0
        var inspectPitch: Float = 0
        var inspectOffsetX: Float = 0
        var inspectOffsetY: Float = 0

        if inspectTimer > 0 {
            let tNorm: Float = sin((1.0 - inspectTimer / inspectDuration) * Float.pi)
            inspectYaw = -tNorm * 1.05
            inspectPitch = tNorm * 0.25
            inspectOffsetX = -tNorm * 0.10
            inspectOffsetY = tNorm * 0.05
        } else if reloadTimer > 0 {
            let rNorm: Float = sin((1.0 - reloadTimer / reloadDuration) * Float.pi)
            inspectPitch = rNorm * 0.45
            inspectOffsetY = -rNorm * 0.06
        }

        weaponRoot.position = SCNVector3(0.32 + bobX + inspectOffsetX, -0.30 - bobWeaponY + inspectOffsetY, -0.58 + recoilZ)
        weaponRoot.eulerAngles = SCNVector3(swingAngle + inspectPitch, inspectYaw, 0)

        if let held = heldNode {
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
            held.physicsBody?.velocity = SCNVector3Zero
            held.physicsBody?.angularVelocity = SCNVector4Zero
            updatePhysBeam(to: nextPos)
        } else {
            removePhysBeam()
        }

        for i in 0..<npcs.count {
            if npcs[i].frozen || npcs[i].node === heldNode { continue }
            npcs[i].walkPhase += dt * (npcs[i].moveSpeed * 1.8)
            let phase: Float = npcs[i].walkPhase
            if let lLeg = npcs[i].node.childNode(withName: "leftLeg", recursively: true),
               let rLeg = npcs[i].node.childNode(withName: "rightLeg", recursively: true) {
                lLeg.eulerAngles.x = sin(phase) * 0.55
                rLeg.eulerAngles.x = -sin(phase) * 0.55
            }

            let nPos = npcs[i].node.position
            let dx: Float = playerPos.x - nPos.x
            let dz: Float = playerPos.z - nPos.z
            let dist: Float = sqrt(dx * dx + dz * dz)
            if dist > 1.5 && dist < 26.0 {
                let dirX: Float = dx / dist
                let dirZ: Float = dz / dist
                npcs[i].node.position.x += dirX * dt * npcs[i].moveSpeed
                npcs[i].node.position.z += dirZ * dt * npcs[i].moveSpeed
                npcs[i].node.eulerAngles.y = atan2(dirX, dirZ)
            }
        }
    }

    // MARK: - HUD (Transparent Round Buttons + Inspect Anim Button)
    private func setupHUD() {
        hudContainer = UIView(frame: view.bounds)
        hudContainer.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        hudContainer.isHidden = true
        view.addSubview(hudContainer)

        fpsLabel = UILabel()
        fpsLabel.text = "FPS: \(fpsLock)"
        fpsLabel.textColor = UIColor(red: 0.25, green: 1.0, blue: 0.35, alpha: 1.0)
        fpsLabel.font = UIFont.monospacedSystemFont(ofSize: 14, weight: .bold)
        fpsLabel.backgroundColor = UIColor.black.withAlphaComponent(0.35)
        fpsLabel.layer.cornerRadius = 10
        fpsLabel.clipsToBounds = true
        fpsLabel.textAlignment = .center
        hudContainer.addSubview(fpsLabel)

        ammoLabel = UILabel()
        ammoLabel.text = "PHYSGUN"
        ammoLabel.textColor = .white
        ammoLabel.font = UIFont.monospacedSystemFont(ofSize: 13, weight: .bold)
        ammoLabel.backgroundColor = UIColor.black.withAlphaComponent(0.35)
        ammoLabel.layer.cornerRadius = 10
        ammoLabel.clipsToBounds = true
        ammoLabel.textAlignment = .center
        hudContainer.addSubview(ammoLabel)

        pauseButton = makeRoundTransparentButton(title: "MENU", fontSize: 12, color: UIColor.darkGray)
        pauseButton.addTarget(self, action: #selector(openPauseMenu), for: .touchUpInside)
        hudContainer.addSubview(pauseButton)

        bigFireButton = makeRoundTransparentButton(title: "FIRE", fontSize: 16, color: UIColor.systemRed)
        bigFireButton.isHidden = true
        bigFireButton.addTarget(self, action: #selector(triggerPrimaryAction), for: .touchUpInside)
        hudContainer.addSubview(bigFireButton)

        physgunButton = makeRoundTransparentButton(title: "PHYS", fontSize: 11, color: UIColor.systemCyan)
        physgunButton.addTarget(self, action: #selector(triggerPhysgunButton), for: .touchUpInside)
        hudContainer.addSubview(physgunButton)

        freezeButton = makeRoundTransparentButton(title: "FREEZE", fontSize: 10, color: UIColor.systemIndigo)
        freezeButton.addTarget(self, action: #selector(triggerFreezeToggle), for: .touchUpInside)
        hudContainer.addSubview(freezeButton)

        reloadButton = makeRoundTransparentButton(title: "RLD", fontSize: 11, color: UIColor.systemYellow)
        reloadButton.addTarget(self, action: #selector(triggerReload), for: .touchUpInside)
        hudContainer.addSubview(reloadButton)

        animButton = makeRoundTransparentButton(title: "INSP", fontSize: 11, color: UIColor.systemPink)
        animButton.addTarget(self, action: #selector(triggerWeaponInspectAnimation), for: .touchUpInside)
        hudContainer.addSubview(animButton)

        jumpButton = makeRoundTransparentButton(title: "JUMP", fontSize: 11, color: UIColor.systemTeal)
        jumpButton.addTarget(self, action: #selector(triggerJump), for: .touchUpInside)
        hudContainer.addSubview(jumpButton)

        dashButton = makeRoundTransparentButton(title: "DASH", fontSize: 11, color: UIColor.systemOrange)
        dashButton.addTarget(self, action: #selector(triggerDash), for: .touchUpInside)
        hudContainer.addSubview(dashButton)

        spawnActionButton = makeRoundTransparentButton(title: "SPAWN", fontSize: 11, color: UIColor.systemGreen)
        spawnActionButton.addTarget(self, action: #selector(openSpawnMenu), for: .touchUpInside)
        hudContainer.addSubview(spawnActionButton)

        actionButton = makeRoundTransparentButton(title: "USE", fontSize: 13, color: UIColor.systemBlue)
        actionButton.addTarget(self, action: #selector(triggerPrimaryAction), for: .touchUpInside)
        hudContainer.addSubview(actionButton)

        slotsBar = UIStackView()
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
            btn.layer.cornerRadius = 10
            btn.layer.borderWidth = 1.5
            btn.addTarget(self, action: #selector(selectSlot(_:)), for: .touchUpInside)
            slotsBar.addArrangedSubview(btn)
            slotButtons.append(btn)
        }

        plusButton = makeRoundTransparentButton(title: "+", fontSize: 20, color: UIColor.systemGreen)
        plusButton.addTarget(self, action: #selector(openSpawnMenu), for: .touchUpInside)
        hudContainer.addSubview(plusButton)

        stickBaseView = UIView(frame: CGRect(x: 0, y: 0, width: 92, height: 92))
        stickBaseView.backgroundColor = UIColor.white.withAlphaComponent(0.14)
        stickBaseView.layer.borderColor = UIColor.white.withAlphaComponent(0.45).cgColor
        stickBaseView.layer.borderWidth = 1.5
        stickBaseView.layer.cornerRadius = 46
        stickBaseView.isHidden = true
        stickBaseView.isUserInteractionEnabled = false
        hudContainer.addSubview(stickBaseView)

        stickKnobView = UIView(frame: CGRect(x: 26, y: 26, width: 40, height: 40))
        stickKnobView.backgroundColor = UIColor.white.withAlphaComponent(0.55)
        stickKnobView.layer.cornerRadius = 20
        stickKnobView.isUserInteractionEnabled = false
        stickBaseView.addSubview(stickKnobView)

        refreshSlotButtons()
        refreshAmmoHUD()
        applyControlLayoutSettings()
    }

    private func makeRoundTransparentButton(title: String, fontSize: CGFloat, color: UIColor) -> UIButton {
        let btn = UIButton(type: .system)
        btn.setTitle(title, for: .normal)
        btn.setTitleColor(.white, for: .normal)
        btn.titleLabel?.font = UIFont.systemFont(ofSize: fontSize, weight: .heavy)
        btn.backgroundColor = color.withAlphaComponent(0.24)
        btn.layer.borderColor = UIColor.white.withAlphaComponent(0.50).cgColor
        btn.layer.borderWidth = 1.3
        btn.clipsToBounds = true
        return btn
    }

    private func editableControlsMap() -> [String: UIView] {
        return [
            "action": actionButton,
            "bigFire": bigFireButton,
            "spawn": spawnActionButton,
            "physgun": physgunButton,
            "freeze": freezeButton,
            "reload": reloadButton,
            "anim": animButton,
            "jump": jumpButton,
            "dash": dashButton,
            "plus": plusButton,
            "slots": slotsBar,
            "pause": pauseButton
        ]
    }

    private func initializeDefaultControlPositions() {
        let w = hudContainer.bounds.width
        let h = hudContainer.bounds.height
        let safeTop: CGFloat = 22
        let row1Y: CGFloat = h - 42
        let row2Y: CGFloat = h - 104

        let circleSize: CGFloat = 54
        actionButton.bounds = CGRect(x: 0, y: 0, width: circleSize, height: circleSize)
        spawnActionButton.bounds = CGRect(x: 0, y: 0, width: circleSize, height: circleSize)
        physgunButton.bounds = CGRect(x: 0, y: 0, width: circleSize, height: circleSize)
        freezeButton.bounds = CGRect(x: 0, y: 0, width: circleSize, height: circleSize)
        reloadButton.bounds = CGRect(x: 0, y: 0, width: circleSize, height: circleSize)
        animButton.bounds = CGRect(x: 0, y: 0, width: circleSize, height: circleSize)
        jumpButton.bounds = CGRect(x: 0, y: 0, width: circleSize, height: circleSize)
        dashButton.bounds = CGRect(x: 0, y: 0, width: circleSize, height: circleSize)
        plusButton.bounds = CGRect(x: 0, y: 0, width: 46, height: 46)
        pauseButton.bounds = CGRect(x: 0, y: 0, width: 58, height: 58)
        bigFireButton.bounds = CGRect(x: 0, y: 0, width: 84, height: 84)
        slotsBar.bounds = CGRect(x: 0, y: 0, width: min(300, max(190, w * 0.38)), height: 44)

        fpsLabel.frame = CGRect(x: 16, y: safeTop, width: 84, height: 28)
        ammoLabel.frame = CGRect(x: 108, y: safeTop, width: 118, height: 28)

        controlCenters["action"] = CGPoint(x: w - 42, y: row1Y)
        controlCenters["spawn"] = CGPoint(x: w - 104, y: row1Y)
        controlCenters["physgun"] = CGPoint(x: w - 166, y: row1Y)
        controlCenters["plus"] = CGPoint(x: w - 222, y: row1Y)
        controlCenters["slots"] = CGPoint(x: min(w * 0.34, w - 420), y: row1Y)

        controlCenters["jump"] = CGPoint(x: w - 42, y: row2Y)
        controlCenters["dash"] = CGPoint(x: w - 104, y: row2Y)
        controlCenters["freeze"] = CGPoint(x: w - 166, y: row2Y)
        controlCenters["reload"] = CGPoint(x: w - 228, y: row2Y)
        controlCenters["anim"] = CGPoint(x: w - 290, y: row2Y)

        controlCenters["pause"] = CGPoint(x: w - 44, y: safeTop + 24)
        controlCenters["bigFire"] = CGPoint(x: 66, y: safeTop + 78)

        for k in controlCenters.keys {
            if controlScales[k] == nil {
                controlScales[k] = 1.0
            }
        }
    }

    private func applyAllControlTransforms() {
        let map = editableControlsMap()
        for (key, viewItem) in map {
            let scale = controlScales[key] ?? 1.0
            viewItem.transform = CGAffineTransform(scaleX: scale, y: scale)
            if let center = controlCenters[key] {
                viewItem.center = center
            }
            if viewItem !== slotsBar {
                viewItem.bounds.size = CGSize(width: viewItem.bounds.width, height: viewItem.bounds.width)
                viewItem.layer.cornerRadius = viewItem.bounds.width * 0.5
            }
            if isEditingControls {
                let isSelected = (selectedEditableKey == key)
                viewItem.layer.borderColor = isSelected ? UIColor.systemYellow.cgColor : UIColor.white.withAlphaComponent(0.75).cgColor
                viewItem.layer.borderWidth = isSelected ? 2.5 : 1.3
            } else {
                viewItem.layer.borderColor = UIColor.white.withAlphaComponent(0.50).cgColor
                viewItem.layer.borderWidth = 1.3
            }
        }
        scaleValueLabel?.text = String(format: "Scale: %.1fx", controlScales[selectedEditableKey ?? ""] ?? 1.0)
    }

    private func applyControlLayoutSettings() {
        bigFireButton.isHidden = !bigTopLeftFireButton
        actionButton.isHidden = bigTopLeftFireButton
        applyAllControlTransforms()
    }

    private func refreshAmmoHUD() {
        let active = slots[selectedSlot] ?? .physgun
        if reloadTimer > 0 {
            ammoLabel?.text = "RELOADING..."
        } else if active.magSize > 0 {
            let cur = ammoByWeapon[active] ?? active.magSize
            ammoLabel?.text = "AMMO: \(cur)/\(active.magSize)"
        } else {
            ammoLabel?.text = active.rawValue.uppercased()
        }
    }

    private func refreshSlotButtons() {
        for (i, btn) in slotButtons.enumerated() {
            let selected = (i == selectedSlot)
            btn.backgroundColor = selected ? UIColor.white.withAlphaComponent(0.32) : UIColor.black.withAlphaComponent(0.35)
            btn.layer.borderColor = selected ? UIColor.systemYellow.cgColor : UIColor.white.withAlphaComponent(0.35).cgColor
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
        if isEditingControls {
            selectedEditableKey = "slots"
            applyAllControlTransforms()
            return
        }
        selectedSlot = sender.tag
        if slots[selectedSlot] == nil {
            slots[selectedSlot] = .cube
        }
        refreshSlotButtons()
        rebuildWeaponModel()
    }

    // MARK: - Simultaneous Multi-Touch: Move Stick + Free Camera Look While Moving
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        guard !isPausedGame && !isInMainMenu else { return }

        if isEditingControls {
            if let t = touches.first {
                let pt = t.location(in: hudContainer)
                let map = editableControlsMap()
                for (key, v) in map {
                    if !v.isHidden && v.frame.insetBy(dx: -12, dy: -12).contains(pt) {
                        selectedEditableKey = key
                        lookTouchId = ObjectIdentifier(t)
                        lastLookPoint = pt
                        applyAllControlTransforms()
                        break
                    }
                }
            }
            return
        }

        for t in touches {
            let tid = ObjectIdentifier(t)
            if tid == stickTouchId || tid == lookTouchId { continue }

            let pt = t.location(in: hudContainer)
            let inLeftStickZone = pt.x < hudContainer.bounds.width * 0.45 && pt.y < hudContainer.bounds.height - 72

            if stickTouchId == nil && inLeftStickZone {
                stickTouchId = tid
                stickOrigin = pt
                stickBaseView.center = pt
                stickKnobView.transform = .identity
                stickBaseView.isHidden = false
                moveInput = .zero
            } else if lookTouchId == nil {
                lookTouchId = tid
                lastLookPoint = pt
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesMoved(touches, with: event)
        guard !isPausedGame && !isInMainMenu else { return }

        if isEditingControls {
            guard let key = selectedEditableKey, let prev = lastLookPoint else { return }
            for t in touches where ObjectIdentifier(t) == lookTouchId {
                let pt = t.location(in: hudContainer)
                let dx = pt.x - prev.x
                let dy = pt.y - prev.y
                lastLookPoint = pt
                let curCenter = controlCenters[key] ?? CGPoint(x: hudContainer.bounds.midX, y: hudContainer.bounds.midY)
                controlCenters[key] = CGPoint(x: curCenter.x + dx, y: curCenter.y + dy)
                applyAllControlTransforms()
            }
            return
        }

        for t in touches {
            let tid = ObjectIdentifier(t)
            let pt = t.location(in: hudContainer)

            if tid == stickTouchId, let origin = stickOrigin {
                let maxRadius: CGFloat = 28
                let dx = pt.x - origin.x
                let dy = pt.y - origin.y
                let dist = hypot(dx, dy)
                let clampedX = dist > maxRadius ? dx / dist * maxRadius : dx
                let clampedY = dist > maxRadius ? dy / dist * maxRadius : dy

                stickKnobView.transform = CGAffineTransform(translationX: clampedX, y: clampedY)
                moveInput = CGPoint(x: clampedX / maxRadius, y: clampedY / maxRadius)
            }

            if tid == lookTouchId {
                if let prev = lastLookPoint {
                    let dx = Float(pt.x - prev.x)
                    let dy = Float(pt.y - prev.y)
                    yaw -= dx * 0.0068
                    let maxPitch: Float = Float.pi * 0.46
                    pitch = max(-maxPitch, min(maxPitch, pitch - dy * 0.0068))
                }
                lastLookPoint = pt
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        for t in touches {
            let tid = ObjectIdentifier(t)
            if tid == stickTouchId {
                releaseFloatingStick()
            }
            if tid == lookTouchId {
                lookTouchId = nil
                lastLookPoint = nil
            }
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)
        for t in touches {
            let tid = ObjectIdentifier(t)
            if tid == stickTouchId {
                releaseFloatingStick()
            }
            if tid == lookTouchId {
                lookTouchId = nil
                lastLookPoint = nil
            }
        }
    }

    private func releaseFloatingStick() {
        stickTouchId = nil
        stickOrigin = nil
        stickBaseView.isHidden = true
        stickKnobView.transform = .identity
        moveInput = .zero
    }

    // MARK: - Main Menu, Map Selection & Settings
    private func showMainMenu() {
        isInMainMenu = true
        isPausedGame = false
        isEditingControls = false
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
        playBtn.addTarget(self, action: #selector(openMapSelectMenu), for: .touchUpInside)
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

    @objc private func openMapSelectMenu() {
        mapSelectOverlay?.removeFromSuperview()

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
        heading.text = "Select Map"
        heading.textColor = .white
        heading.textAlignment = .center
        heading.font = UIFont.boldSystemFont(ofSize: 22)
        stack.addArrangedSubview(heading)

        let constructBtn = makeMenuButton(title: "gm_construct", color: UIColor.systemGreen)
        constructBtn.addTarget(self, action: #selector(launchConstructMap), for: .touchUpInside)
        stack.addArrangedSubview(constructBtn)

        let flatgrassBtn = makeMenuButton(title: "gm_flatgrass", color: UIColor.systemTeal)
        flatgrassBtn.addTarget(self, action: #selector(launchFlatgrassMap), for: .touchUpInside)
        stack.addArrangedSubview(flatgrassBtn)

        let backBtn = makeMenuButton(title: "Back", color: UIColor.darkGray)
        backBtn.addTarget(self, action: #selector(closeMapSelectMenu), for: .touchUpInside)
        stack.addArrangedSubview(backBtn)

        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: overlay.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: overlay.centerYAnchor),
            stack.widthAnchor.constraint(equalToConstant: 280)
        ])

        view.addSubview(overlay)
        mapSelectOverlay = overlay
    }

    @objc private func launchConstructMap() {
        launchSelectedMap(.construct)
    }

    @objc private func launchFlatgrassMap() {
        launchSelectedMap(.flatgrass)
    }

    private func launchSelectedMap(_ map: MapId) {
        loadMap(map)
        setupInitialEntities()
        mapSelectOverlay?.removeFromSuperview()
        mapSelectOverlay = nil
        mainMenuOverlay?.removeFromSuperview()
        mainMenuOverlay = nil
        isInMainMenu = false
        isPausedGame = false
        hudContainer.isHidden = false
        if controlCenters.isEmpty {
            initializeDefaultControlPositions()
        }
        applyAllControlTransforms()
    }

    @objc private func closeMapSelectMenu() {
        mapSelectOverlay?.removeFromSuperview()
        mapSelectOverlay = nil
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

        let editLayoutBtn = makeMenuButton(title: "Edit Buttons & Slots (Move / Resize)", color: UIColor.systemPurple)
        editLayoutBtn.addTarget(self, action: #selector(startControlsLayoutEditor), for: .touchUpInside)
        stack.addArrangedSubview(editLayoutBtn)

        let modeTitle = bigTopLeftFireButton ? "Fire Button: Big Top-Left" : "Fire Button: Standard Right"
        let fireSizeBtn = makeMenuButton(title: modeTitle, color: UIColor.systemOrange)
        fireSizeBtn.addTarget(self, action: #selector(toggleFireButtonMode(_:)), for: .touchUpInside)
        stack.addArrangedSubview(fireSizeBtn)

        let resetBtn = makeMenuButton(title: "Reset Layout", color: UIColor.systemRed)
        resetBtn.addTarget(self, action: #selector(resetControlLayout), for: .touchUpInside)
        stack.addArrangedSubview(resetBtn)

        let backBtn = makeMenuButton(title: "Back", color: UIColor.darkGray)
        backBtn.addTarget(self, action: #selector(closeControlsSettings), for: .touchUpInside)
        stack.addArrangedSubview(backBtn)

        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: overlay.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: overlay.centerYAnchor),
            stack.widthAnchor.constraint(equalToConstant: 300)
        ])

        view.addSubview(overlay)
        controlsSettingsOverlay = overlay
    }

    @objc private func startControlsLayoutEditor() {
        controlsSettingsOverlay?.removeFromSuperview()
        controlsSettingsOverlay = nil
        settingsOverlay?.removeFromSuperview()
        settingsOverlay = nil
        pauseMenuOverlay?.removeFromSuperview()
        pauseMenuOverlay = nil
        mainMenuOverlay?.removeFromSuperview()
        mainMenuOverlay = nil

        isInMainMenu = false
        isPausedGame = false
        isEditingControls = true
        hudContainer.isHidden = false
        if controlCenters.isEmpty {
            initializeDefaultControlPositions()
        }
        if selectedEditableKey == nil {
            selectedEditableKey = "action"
        }
        showControlsEditorBar()
        applyAllControlTransforms()
    }

    private func showControlsEditorBar() {
        controlsEditorBar?.removeFromSuperview()
        let bar = UIView(frame: CGRect(x: 20, y: 60, width: hudContainer.bounds.width - 40, height: 48))
        bar.backgroundColor = UIColor.black.withAlphaComponent(0.78)
        bar.layer.cornerRadius = 12
        bar.layer.borderColor = UIColor.systemYellow.cgColor
        bar.layer.borderWidth = 1.5

        let lbl = UILabel(frame: CGRect(x: 10, y: 8, width: 105, height: 32))
        lbl.textColor = .white
        lbl.font = UIFont.monospacedSystemFont(ofSize: 13, weight: .bold)
        lbl.text = String(format: "Scale: %.1fx", controlScales[selectedEditableKey ?? ""] ?? 1.0)
        bar.addSubview(lbl)
        scaleValueLabel = lbl

        let minusBtn = UIButton(type: .system)
        minusBtn.frame = CGRect(x: 122, y: 8, width: 38, height: 32)
        minusBtn.setTitle("-", for: .normal)
        minusBtn.setTitleColor(.white, for: .normal)
        minusBtn.titleLabel?.font = UIFont.boldSystemFont(ofSize: 20)
        minusBtn.backgroundColor = UIColor.systemRed.withAlphaComponent(0.75)
        minusBtn.layer.cornerRadius = 8
        minusBtn.addTarget(self, action: #selector(decreaseSelectedControlScale), for: .touchUpInside)
        bar.addSubview(minusBtn)

        let plusBtn = UIButton(type: .system)
        plusBtn.frame = CGRect(x: 166, y: 8, width: 38, height: 32)
        plusBtn.setTitle("+", for: .normal)
        plusBtn.setTitleColor(.white, for: .normal)
        plusBtn.titleLabel?.font = UIFont.boldSystemFont(ofSize: 20)
        plusBtn.backgroundColor = UIColor.systemGreen.withAlphaComponent(0.75)
        plusBtn.layer.cornerRadius = 8
        plusBtn.addTarget(self, action: #selector(increaseSelectedControlScale), for: .touchUpInside)
        bar.addSubview(plusBtn)

        let doneBtn = UIButton(type: .system)
        doneBtn.frame = CGRect(x: bar.bounds.width - 78, y: 8, width: 68, height: 32)
        doneBtn.setTitle("DONE", for: .normal)
        doneBtn.setTitleColor(.white, for: .normal)
        doneBtn.titleLabel?.font = UIFont.boldSystemFont(ofSize: 13)
        doneBtn.backgroundColor = UIColor.systemBlue.withAlphaComponent(0.85)
        doneBtn.layer.cornerRadius = 8
        doneBtn.addTarget(self, action: #selector(finishControlsLayoutEditor), for: .touchUpInside)
        bar.addSubview(doneBtn)

        hudContainer.addSubview(bar)
        controlsEditorBar = bar
    }

    @objc private func increaseSelectedControlScale() {
        let key = selectedEditableKey ?? "action"
        let cur = controlScales[key] ?? 1.0
        controlScales[key] = min(2.0, cur + 0.15)
        applyAllControlTransforms()
    }

    @objc private func decreaseSelectedControlScale() {
        let key = selectedEditableKey ?? "action"
        let cur = controlScales[key] ?? 1.0
        controlScales[key] = max(0.6, cur - 0.15)
        applyAllControlTransforms()
    }

    @objc private func finishControlsLayoutEditor() {
        isEditingControls = false
        controlsEditorBar?.removeFromSuperview()
        controlsEditorBar = nil
        applyAllControlTransforms()
    }

    @objc private func resetControlLayout() {
        controlScales.removeAll()
        controlCenters.removeAll()
        initializeDefaultControlPositions()
        applyAllControlTransforms()
    }

    @objc private func toggleFireButtonMode(_ sender: UIButton) {
        bigTopLeftFireButton.toggle()
        applyControlLayoutSettings()
        sender.setTitle(
            bigTopLeftFireButton ? "Fire Button: Big Top-Left" : "Fire Button: Standard Right",
            for: .normal
        )
    }

    @objc private func closeControlsSettings() {
        controlsSettingsOverlay?.removeFromSuperview()
        controlsSettingsOverlay = nil
    }

    // MARK: - Spawn Menu & Pause Menu
    @objc private func openSpawnMenu() {
        guard spawnMenuOverlay == nil && !isInMainMenu && !isEditingControls else { return }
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
            if ammoByWeapon[item] == nil && item.magSize > 0 {
                ammoByWeapon[item] = item.magSize
            }
            refreshSlotButtons()
            rebuildWeaponModel()
        } else {
            let forward = vecNorm(cameraNode.presentation.worldFront)
            let sx: Float = playerPos.x + forward.x * 3.5
            let sy: Float = max(0.9, playerPos.y + forward.y * 2.5)
            let sz: Float = playerPos.z + forward.z * 3.5
            spawnEntity(item, at: SCNVector3(sx, sy, sz))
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
        isEditingControls = false
        controlsEditorBar?.removeFromSuperview()
        controlsEditorBar = nil
        applyAllControlTransforms()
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
