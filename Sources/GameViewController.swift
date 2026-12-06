import UIKit
import SceneKit

final class GameViewController: UIViewController, SCNSceneRendererDelegate {

    // MARK: - Types
    private enum SpawnItem: String, CaseIterable {
        // Blocks & Props
        case cube = "Куб"
        case sphere = "Шар"
        case cylinder = "Цилиндр"
        case cone = "Конус"
        case barrel = "Взрыв бочка"
        case crate = "Ящик"

        // NPCs
        case citizen = "Житель"
        case zombie = "Зомби"
        case armedNpc = "NPC с пушкой"

        // Weapons
        case physgun = "Physgun"
        case crowbar = "Монтировка"
        case pistol = "Пистолет"
        case shotgun = "Дробовик"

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
            case .barrel: return "TNT"
            case .crate: return "BOX"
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
        var attackCooldown: Float = 0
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

    // Weapon & Physgun state
    private var slots: [SpawnItem?] = [.physgun, .crowbar, .pistol, .shotgun, .barrel, .crate]
    private var selectedSlot: Int = 0
    private var weaponSwingProgress: Float = 0
    private var weaponRecoil: Float = 0
    private var heldPropNode: SCNNode?
    private var heldDistance: Float = 4.2
    private var walkBobPhase: Float = 0

    // Entities
    private var npcs: [NpcData] = []
    private var props: [PropData] = []

    // UI
    private var fpsLabel: UILabel!
    private var pauseButton: UIButton!
    private var slotButtons: [UIButton] = []
    private var plusButton: UIButton!
    private var stickBaseView: UIView!
    private var stickKnobView: UIView!
    private var actionButton: UIButton!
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

        lastRenderTime = CACurrentMediaTime()
    }

    override var prefersStatusBarHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .allButUpsideDown }

    // MARK: - Scene Setup
    private func setupScene() {
        sceneView = SCNView(frame: view.bounds)
        sceneView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        sceneView.backgroundColor = UIColor(red: 0.45, green: 0.72, blue: 0.95, alpha: 1.0)
        sceneView.preferredFramesPerSecond = 60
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
        sun.eulerAngles = SCNVector3(-Float.pi / 3.2, Float.pi / 5, 0)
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
        // Зелёный пол-трава
        let groundGeo = SCNBox(width: 90, height: 2, length: 90, chamferRadius: 0)
        let groundMat = SCNMaterial()
        groundMat.diffuse.contents = UIColor(red: 0.20, green: 0.56, blue: 0.18, alpha: 1.0)
        groundMat.roughness.contents = 0.9
        groundGeo.materials = [groundMat]

        let groundNode = SCNNode(geometry: groundGeo)
        groundNode.position = SCNVector3(0, -1.0, 0)
        groundNode.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
        scene.rootNode.addChildNode(groundNode)

        // Объёмные пучки травы
        let grassMat = SCNMaterial()
        grassMat.diffuse.contents = UIColor(red: 0.28, green: 0.72, blue: 0.22, alpha: 1.0)
        let bladeGeo = SCNBox(width: 0.05, height: 0.42, length: 0.02, chamferRadius: 0)
        bladeGeo.materials = [grassMat]

        let grassCluster = SCNNode()
        for i in 0..<180 {
            let angle = Float(i) * 2.39996
            let radius = sqrt(Float(i) / 180.0) * 38.0
            let gx = cos(angle) * radius
            let gz = sin(angle) * radius

            // Не ставим траву внутри бассейна
            if abs(gx - (-8.0)) < 4.8 && abs(gz - 2.0) < 6.8 { continue }

            let tuft = SCNNode()
            tuft.position = SCNVector3(gx, 0, gz)
            for b in 0..<3 {
                let blade = SCNNode(geometry: bladeGeo)
                blade.position = SCNVector3(Float(b - 1) * 0.04, 0.2, 0)
                blade.eulerAngles = SCNVector3(Float(b - 1) * 0.22, Float(b) * 0.7, 0.12)
                tuft.addChildNode(blade)
            }
            grassCluster.addChildNode(tuft)
        }
        scene.rootNode.addChildNode(grassCluster)

        // Бассейн глубиной 3.4 м (выше роста персонажа ~1.75 м) на (-8, y, 2)
        buildPoolWithLadder(at: SCNVector3(-8.0, 0.0, 2.0))
    }

    private func buildPoolWithLadder(at center: SCNVector3) {
        let poolW: CGFloat = 8.0
        let poolL: CGFloat = 12.0
        let poolDepth: Float = 3.4
        let wallThick: CGFloat = 0.5

        let wallMat = SCNMaterial()
        wallMat.diffuse.contents = UIColor(red: 0.78, green: 0.86, blue: 0.92, alpha: 1.0)

        let bottomGeo = SCNBox(width: poolW, height: 0.4, length: poolL, chamferRadius: 0)
        bottomGeo.materials = [wallMat]
        let bottomNode = SCNNode(geometry: bottomGeo)
        bottomNode.position = SCNVector3(center.x, -poolDepth - 0.2, center.z)
        bottomNode.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
        scene.rootNode.addChildNode(bottomNode)

        let sideNSGeo = SCNBox(width: poolW + wallThick * 2, height: CGFloat(poolDepth), length: wallThick, chamferRadius: 0)
        sideNSGeo.materials = [wallMat]

        let northWall = SCNNode(geometry: sideNSGeo)
        northWall.position = SCNVector3(center.x, -poolDepth / 2, center.z - poolL / 2 - Float(wallThick) / 2)
        northWall.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
        scene.rootNode.addChildNode(northWall)

        let southWall = SCNNode(geometry: sideNSGeo)
        southWall.position = SCNVector3(center.x, -poolDepth / 2, center.z + poolL / 2 + Float(wallThick) / 2)
        southWall.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
        scene.rootNode.addChildNode(southWall)

        let sideEWGeo = SCNBox(width: wallThick, height: CGFloat(poolDepth), length: poolL, chamferRadius: 0)
        sideEWGeo.materials = [wallMat]

        let westWall = SCNNode(geometry: sideEWGeo)
        westWall.position = SCNVector3(center.x - poolW / 2 - Float(wallThick) / 2, -poolDepth / 2, center.z)
        westWall.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
        scene.rootNode.addChildNode(westWall)

        let eastWall = SCNNode(geometry: sideEWGeo)
        eastWall.position = SCNVector3(center.x + poolW / 2 + Float(wallThick) / 2, -poolDepth / 2, center.z)
        eastWall.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
        scene.rootNode.addChildNode(eastWall)

        // Вода
        let waterGeo = SCNBox(width: poolW - 0.1, height: CGFloat(poolDepth - 0.25), length: poolL - 0.1, chamferRadius: 0)
        let waterMat = SCNMaterial()
        waterMat.diffuse.contents = UIColor(red: 0.10, green: 0.58, blue: 0.92, alpha: 0.52)
        waterMat.transparency = 0.52
        waterGeo.materials = [waterMat]

        waterNode = SCNNode(geometry: waterGeo)
        waterNode.position = SCNVector3(center.x, -(poolDepth - 0.25) / 2, center.z)
        scene.rootNode.addChildNode(waterNode)

        // Лестница в бассейне (справа у бортика)
        let ladderMat = SCNMaterial()
        ladderMat.diffuse.contents = UIColor(white: 0.85, alpha: 1.0)
        ladderMat.metalness.contents = 0.7

        let railGeo = SCNCylinder(radius: 0.04, height: CGFloat(poolDepth + 0.7))
        railGeo.materials = [ladderMat]

        let ladderGroup = SCNNode()
        ladderGroup.position = SCNVector3(center.x + Float(poolW) / 2 - 0.45, -poolDepth / 2 + 0.35, center.z + 2.5)

        let leftRail = SCNNode(geometry: railGeo)
        leftRail.position = SCNVector3(0, 0, -0.35)
        let rightRail = SCNNode(geometry: railGeo)
        rightRail.position = SCNVector3(0, 0, 0.35)
        ladderGroup.addChildNode(leftRail)
        ladderGroup.addChildNode(rightRail)

        let stepGeo = SCNCylinder(radius: 0.025, height: 0.7)
        stepGeo.materials = [ladderMat]
        for s in 0..<8 {
            let step = SCNNode(geometry: stepGeo)
            step.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
            step.position = SCNVector3(-0.18, -Float(poolDepth) / 2 + 0.45 + Float(s) * 0.42, 0)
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

    // MARK: - Weapon Models (3D Crowbar, Physgun, Guns)
    private func rebuildWeaponModel() {
        weaponRoot.childNodes.forEach { $0.removeFromParentNode() }
        let active = slots[selectedSlot] ?? .physgun

        switch active {
        case .physgun:
            let bodyMat = SCNMaterial()
            bodyMat.diffuse.contents = UIColor(white: 0.22, alpha: 1.0)
            bodyMat.metalness.contents = 0.6

            let glowMat = SCNMaterial()
            glowMat.diffuse.contents = UIColor.cyan
            glowMat.emission.contents = UIColor(red: 0.1, green: 0.85, blue: 1.0, alpha: 1.0)

            let body = SCNNode(geometry: SCNBox(width: 0.11, height: 0.13, length: 0.36, chamferRadius: 0.02))
            body.geometry?.materials = [bodyMat]
            weaponRoot.addChildNode(body)

            let core = SCNNode(geometry: SCNCylinder(radius: 0.028, height: 0.38))
            core.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
            core.position = SCNVector3(0, 0.02, -0.05)
            core.geometry?.materials = [glowMat]
            weaponRoot.addChildNode(core)

            for side: Float in [-1, 1] {
                let prong = SCNNode(geometry: SCNBox(width: 0.025, height: 0.025, length: 0.24, chamferRadius: 0.005))
                prong.position = SCNVector3(side * 0.055, 0.02, -0.24)
                prong.eulerAngles = SCNVector3(0, -side * 0.18, 0)
                prong.geometry?.materials = [glowMat]
                weaponRoot.addChildNode(prong)
            }

        case .crowbar:
            // Объёмная монтировка с изгибом на конце
            let metalMat = SCNMaterial()
            metalMat.diffuse.contents = UIColor(red: 0.82, green: 0.12, blue: 0.12, alpha: 1.0)
            metalMat.metalness.contents = 0.75
            metalMat.roughness.contents = 0.3

            let shaft = SCNNode(geometry: SCNCylinder(radius: 0.018, height: 0.56))
            shaft.eulerAngles = SCNVector3(Float.pi / 2 - 0.15, 0, 0)
            shaft.position = SCNVector3(0, 0, -0.18)
            shaft.geometry?.materials = [metalMat]
            weaponRoot.addChildNode(shaft)

            let tip = SCNNode(geometry: SCNBox(width: 0.036, height: 0.02, length: 0.12, chamferRadius: 0.004))
            tip.position = SCNVector3(0, 0.03, -0.46)
            tip.eulerAngles = SCNVector3(0.45, 0, 0)
            tip.geometry?.materials = [metalMat]
            weaponRoot.addChildNode(tip)

        case .pistol:
            let gunMat = SCNMaterial()
            gunMat.diffuse.contents = UIColor(white: 0.18, alpha: 1.0)
            gunMat.metalness.contents = 0.7

            let slide = SCNNode(geometry: SCNBox(width: 0.055, height: 0.065, length: 0.26, chamferRadius: 0.01))
            slide.position = SCNVector3(0, 0.03, -0.10)
            slide.geometry?.materials = [gunMat]
            weaponRoot.addChildNode(slide)

            let grip = SCNNode(geometry: SCNBox(width: 0.05, height: 0.14, length: 0.07, chamferRadius: 0.01))
            grip.position = SCNVector3(0, -0.05, -0.01)
            grip.eulerAngles = SCNVector3(-0.22, 0, 0)
            grip.geometry?.materials = [gunMat]
            weaponRoot.addChildNode(grip)

        case .shotgun:
            let darkMat = SCNMaterial()
            darkMat.diffuse.contents = UIColor(white: 0.15, alpha: 1.0)
            darkMat.metalness.contents = 0.75

            let woodMat = SCNMaterial()
            woodMat.diffuse.contents = UIColor(red: 0.45, green: 0.22, blue: 0.08, alpha: 1.0)

            let barrel = SCNNode(geometry: SCNCylinder(radius: 0.022, height: 0.52))
            barrel.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
            barrel.position = SCNVector3(0, 0.03, -0.22)
            barrel.geometry?.materials = [darkMat]
            weaponRoot.addChildNode(barrel)

            let pump = SCNNode(geometry: SCNBox(width: 0.065, height: 0.06, length: 0.18, chamferRadius: 0.01))
            pump.position = SCNVector3(0, 0.005, -0.28)
            pump.geometry?.materials = [woodMat]
            weaponRoot.addChildNode(pump)

            let stock = SCNNode(geometry: SCNBox(width: 0.06, height: 0.09, length: 0.24, chamferRadius: 0.015))
            stock.position = SCNVector3(0, -0.02, 0.06)
            stock.eulerAngles = SCNVector3(-0.12, 0, 0)
            stock.geometry?.materials = [woodMat]
            weaponRoot.addChildNode(stock)

        default:
            break
        }
    }

    // MARK: - Spawning Blocks, NPCs, Weapons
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
            npcNode.position = SCNVector3(pos.x, max(0, pos.y), pos.z)
            scene.rootNode.addChildNode(npcNode)
            npcs.append(NpcData(
                node: npcNode,
                hp: item == .zombie ? 80 : 60,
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

        case .barrel:
            let geo = SCNCylinder(radius: 0.48, height: 1.25)
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor.systemRed
            geo.materials = [mat]
            propNode.geometry = geo
            propNode.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
            hp = 20
            mass = 2.5

        case .crate:
            let geo = SCNBox(width: 1.1, height: 1.1, length: 1.1, chamferRadius: 0.02)
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor(red: 0.66, green: 0.43, blue: 0.20, alpha: 1.0)
            geo.materials = [mat]
            propNode.geometry = geo
            propNode.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
            hp = 25
            mass = 1.4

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

    // MARK: - Weapon Actions & Combat
    @objc private func triggerPrimaryAction() {
        guard !isPausedGame else { return }
        let active = slots[selectedSlot] ?? .physgun

        weaponSwingProgress = 1.0
        weaponRecoil = 1.0

        let origin = cameraNode.presentation.worldPosition
        let forward = cameraNode.presentation.worldFront

        if active == .physgun {
            if heldPropNode != nil {
                // Зафиксировать/отпустить объект
                heldPropNode?.physicsBody?.isAffectedByGravity = !(props.first(where: { $0.node === heldPropNode })?.frozen ?? false)
                heldPropNode = nil
                removePhysBeam()
            } else {
                let end = SCNVector3(origin.x + forward.x * 14, origin.y + forward.y * 14, origin.z + forward.z * 14)
                if let hit = scene.rootNode.hitTestWithSegment(from: origin, to: end, options: nil).first,
                   let propNode = findPropRoot(from: hit.node) {
                    heldPropNode = propNode
                    heldDistance = max(2.2, min(8.0, Float(simddist(simd_float3(origin), simd_float3(propNode.presentation.worldPosition)))))
                    propNode.physicsBody?.velocity = SCNVector3Zero
                    propNode.physicsBody?.angularVelocity = SCNVector4Zero
                    propNode.physicsBody?.isAffectedByGravity = false
                }
            }
            return
        }

        if active == .crowbar {
            let end = SCNVector3(origin.x + forward.x * 3.0, origin.y + forward.y * 3.0, origin.z + forward.z * 3.0)
            if let hit = scene.rootNode.hitTestWithSegment(from: origin, to: end, options: nil).first {
                applyHit(atNode: hit.node, point: hit.worldCoordinates, impulseDir: forward, force: 9.5, damage: 35)
            }
            return
        }

        if active == .pistol || active == .shotgun {
            let pellets = (active == .shotgun) ? 6 : 1
            let spread: Float = (active == .shotgun) ? 0.07 : 0.008
            let force: Float = (active == .shotgun) ? 11.0 : 6.5
            let dmg: Float = (active == .shotgun) ? 22.0 : 28.0

            for _ in 0..<pellets {
                let dx = forward.x + Float.random(in: -spread...spread)
                let dy = forward.y + Float.random(in: -spread...spread)
                let dz = forward.z + Float.random(in: -spread...spread)
                let dir = simd_normalize(simd_float3(dx, dy, dz))
                let end = SCNVector3(origin.x + dir.x * 65, origin.y + dir.y * 65, origin.z + dir.z * 65)

                if let hit = scene.rootNode.hitTestWithSegment(from: origin, to: end, options: nil).first {
                    applyHit(atNode: hit.node, point: hit.worldCoordinates, impulseDir: SCNVector3(dir), force: force, damage: dmg)
                }
            }
        }
    }

    @objc private func toggleFreezeHeldProp() {
        guard let held = heldPropNode, let idx = props.firstIndex(where: { $0.node === held }) else { return }
        props[idx].frozen.toggle()
        let frozen = props[idx].frozen
        held.physicsBody?.isAffectedByGravity = !frozen
        held.physicsBody?.type = frozen ? .static : .dynamic
        heldPropNode = nil
        removePhysBeam()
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

    private func applyHit(atNode node: SCNNode, point: SCNVector3, impulseDir: SCNVector3, force: Float, damage: Float) {
        if let propNode = findPropRoot(from: node), let pIdx = props.firstIndex(where: { $0.node === propNode }) {
            props[pIdx].hp -= damage
            propNode.physicsBody?.applyForce(
                SCNVector3(impulseDir.x * force, impulseDir.y * force + 2.0, impulseDir.z * force),
                asImpulse: true
            )

            if props[pIdx].hp <= 0 {
                let kind = props[pIdx].kind
                let pos = propNode.presentation.worldPosition
                propNode.removeFromParentNode()
                props.remove(at: pIdx)

                if kind == .barrel {
                    triggerExplosion(at: pos)
                } else if kind == .crate {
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

        let cVec = simd_float3(center)
        for p in props {
            let pVec = simd_float3(p.node.presentation.worldPosition)
            let dist = simddist(cVec, pVec)
            if dist < 8.0 && dist > 0.01 {
                let dir = simd_normalize(pVec - cVec)
                p.node.physicsBody?.applyForce(SCNVector3(dir.x * 22, 10, dir.z * 22), asImpulse: true)
            }
        }

        for i in stride(from: npcs.count - 1, through: 0, by: -1) {
            let nVec = simd_float3(npcs[i].node.presentation.worldPosition)
            if simddist(cVec, nVec) < 7.5 {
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
            splinter.position = SCNVector3(
                center.x + Float.random(in: -0.4...0.4),
                center.y + Float.random(in: 0.2...0.8),
                center.z + Float.random(in: -0.4...0.4)
            )
            splinter.physicsBody = SCNPhysicsBody(type: .dynamic, shape: nil)
            splinter.physicsBody?.applyForce(
                SCNVector3(Float.random(in: -5...5), Float.random(in: 3...7), Float.random(in: -5...5)),
                asImpulse: true
            )
            scene.rootNode.addChildNode(splinter)
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                splinter.removeFromParentNode()
            }
        }
    }

    private func updatePhysBeam(to targetPos: SCNVector3) {
        removePhysBeam()
        let start = weaponRoot.presentation.worldPosition
        let vStart = simd_float3(start)
        let vEnd = simd_float3(targetPos)
        let diff = vEnd - vStart
        let len = simd_length(diff)
        guard len > 0.05 else { return }

        let beamGeo = SCNCylinder(radius: 0.025, height: CGFloat(len))
        let beamMat = SCNMaterial()
        beamMat.diffuse.contents = UIColor.cyan
        beamMat.emission.contents = UIColor(red: 0.1, green: 0.9, blue: 1.0, alpha: 1.0)
        beamGeo.materials = [beamMat]

        let beam = SCNNode(geometry: beamGeo)
        beam.position = SCNVector3((vStart + vEnd) * 0.5)
        let up = simd_float3(0, 1, 0)
        let dir = diff / len
        let axis = simd_cross(up, dir)
        let dotVal = max(-1, min(1, simd_dot(up, dir)))
        let angle = acos(dotVal)
        if simd_length(axis) > 0.0001 {
            beam.rotation = SCNVector4(axis.x, axis.y, axis.z, angle)
        }
        scene.rootNode.addChildNode(beam)
        physBeamNode = beam
    }

    private func removePhysBeam() {
        physBeamNode?.removeFromParentNode()
        physBeamNode = nil
    }

    // MARK: - Frame Loop (60 FPS + Smooth Animations)
    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        let rawDt = time - lastRenderTime
        lastRenderTime = time
        let dt = Float(min(max(rawDt, 1.0 / 120.0), 0.05))

        frameAccumulator += rawDt
        frameCounter += 1
        if frameAccumulator >= 0.35 {
            let fps = Int(round(Double(frameCounter) / frameAccumulator))
            frameAccumulator = 0
            frameCounter = 0
            DispatchQueue.main.async { [weak self] in
                self?.fpsLabel?.text = "FPS: \(min(fps, 60))"
            }
        }

        if isPausedGame { return }

        DispatchQueue.main.async { [weak self] in
            self?.stepSimulation(dt: dt)
        }
    }

    private func stepSimulation(dt: Float) {
        let forwardXZ = simd_normalize(simd_float3(sin(yaw), 0, -cos(yaw)))
        let rightXZ = simd_normalize(simd_float3(cos(yaw), 0, sin(yaw)))

        let speed: Float = 6.2
        let moveVec = (forwardXZ * Float(-moveInput.y) + rightXZ * Float(moveInput.x)) * speed

        if simd_length(moveVec) > 0.05 {
            walkBobPhase += dt * 11.0
        } else {
            walkBobPhase = 0
        }

        playerPos.x += moveVec.x * dt
        playerPos.z += moveVec.z * dt
        playerPos.x = max(-42, min(42, playerPos.x))
        playerPos.z = max(-42, min(42, playerPos.z))

        // Проверка попадания в глубокий бассейн (-8, 2) размером 8x12 и глубиной 3.4
        let inPool = abs(playerPos.x - (-8.0)) < 3.6 && abs(playerPos.z - 2.0) < 5.6
        if inPool {
            let targetY: Float = -2.2
            playerPos.y += (targetY - playerPos.y) * min(1.0, dt * 6.0)
        } else {
            playerPos.y += (playerEyeHeight - playerPos.y) * min(1.0, dt * 10.0)
        }

        let bobY = sin(walkBobPhase) * 0.045
        cameraNode.position = SCNVector3(playerPos.x, playerPos.y + bobY, playerPos.z)
        cameraNode.eulerAngles = SCNVector3(pitch, -yaw, 0)

        // Анимация оружия (отдача и взмах)
        weaponRecoil = max(0, weaponRecoil - dt * 6.5)
        weaponSwingProgress = max(0, weaponSwingProgress - dt * 5.0)

        let swingAngle = -sin(weaponSwingProgress * Float.pi) * 0.85
        let recoilZ = weaponRecoil * 0.11
        let bobX = cos(walkBobPhase * 0.5) * 0.015
        let bobWeaponY = abs(sin(walkBobPhase * 0.5)) * 0.015

        weaponRoot.position = SCNVector3(0.34 + bobX, -0.32 - bobWeaponY, -0.62 + recoilZ)
        weaponRoot.eulerAngles = SCNVector3(swingAngle, 0, 0)

        // Удержание объекта Physgun
        if let held = heldPropNode {
            let camWorld = cameraNode.presentation.worldPosition
            let camFront = cameraNode.presentation.worldFront
            let desired = SCNVector3(
                camWorld.x + camFront.x * heldDistance,
                camWorld.y + camFront.y * heldDistance,
                camWorld.z + camFront.z * heldDistance
            )
            let cur = held.presentation.worldPosition
            let nextPos = SCNVector3(
                cur.x + (desired.x - cur.x) * min(1.0, dt * 16.0),
                cur.y + (desired.y - cur.y) * min(1.0, dt * 16.0),
                cur.z + (desired.z - cur.z) * min(1.0, dt * 16.0)
            )
            held.position = nextPos
            updatePhysBeam(to: nextPos)
        }

        // Анимация и поведение NPC
        for i in 0..<npcs.count {
            npcs[i].walkPhase += dt * 5.0
            let phase = npcs[i].walkPhase
            if let lLeg = npcs[i].node.childNode(withName: "leftLeg", recursively: true),
               let rLeg = npcs[i].node.childNode(withName: "rightLeg", recursively: true) {
                lLeg.eulerAngles.x = sin(phase) * 0.55
                rLeg.eulerAngles.x = -sin(phase) * 0.55
            }

            if npcs[i].isZombie {
                let nPos = npcs[i].node.position
                let toPlayer = simd_float3(playerPos.x - nPos.x, 0, playerPos.z - nPos.z)
                let dist = simd_length(toPlayer)
                if dist > 1.4 && dist < 24.0 {
                    let dir = toPlayer / dist
                    npcs[i].node.position.x += dir.x * dt * 2.1
                    npcs[i].node.position.z += dir.z * dt * 2.1
                    npcs[i].node.eulerAngles.y = atan2(dir.x, dir.z)
                }
            }
        }
    }

    // MARK: - HUD: Top FPS & Pause, Bottom 6 Slots + '+' + Joystick
    private func setupHUD() {
        // Верхняя панель: FPS + Пауза
        fpsLabel = UILabel()
        fpsLabel.translatesAutoresizingMaskIntoConstraints = false
        fpsLabel.text = "FPS: 60"
        fpsLabel.textColor = UIColor(red: 0.25, green: 1.0, blue: 0.35, alpha: 1.0)
        fpsLabel.font = UIFont.monospacedSystemFont(ofSize: 15, weight: .bold)
        fpsLabel.backgroundColor = UIColor.black.withAlphaComponent(0.6)
        fpsLabel.layer.cornerRadius = 8
        fpsLabel.clipsToBounds = true
        fpsLabel.textAlignment = .center
        view.addSubview(fpsLabel)

        pauseButton = UIButton(type: .system)
        pauseButton.translatesAutoresizingMaskIntoConstraints = false
        pauseButton.setTitle("II Меню", for: .normal)
        pauseButton.setTitleColor(.white, for: .normal)
        pauseButton.titleLabel?.font = UIFont.systemFont(ofSize: 14, weight: .bold)
        pauseButton.backgroundColor = UIColor.black.withAlphaComponent(0.65)
        pauseButton.layer.cornerRadius = 8
        pauseButton.addTarget(self, action: #selector(openPauseMenu), for: .touchUpInside)
        view.addSubview(pauseButton)

        // Кнопка действия (выстрел / удар / захват) справа
        actionButton = UIButton(type: .system)
        actionButton.translatesAutoresizingMaskIntoConstraints = false
        actionButton.setTitle("USE", for: .normal)
        actionButton.setTitleColor(.white, for: .normal)
        actionButton.titleLabel?.font = UIFont.systemFont(ofSize: 15, weight: .heavy)
        actionButton.backgroundColor = UIColor.systemBlue.withAlphaComponent(0.8)
        actionButton.layer.cornerRadius = 30
        actionButton.addTarget(self, action: #selector(triggerPrimaryAction), for: .touchUpInside)
        view.addSubview(actionButton)

        // Движение (виртуальный стик) внизу слева
        stickBaseView = UIView()
        stickBaseView.translatesAutoresizingMaskIntoConstraints = false
        stickBaseView.backgroundColor = UIColor.white.withAlphaComponent(0.18)
        stickBaseView.layer.borderColor = UIColor.white.withAlphaComponent(0.45).cgColor
        stickBaseView.layer.borderWidth = 1.5
        stickBaseView.layer.cornerRadius = 46
        view.addSubview(stickBaseView)

        stickKnobView = UIView()
        stickKnobView.translatesAutoresizingMaskIntoConstraints = false
        stickKnobView.backgroundColor = UIColor.white.withAlphaComponent(0.75)
        stickKnobView.layer.cornerRadius = 20
        stickBaseView.addSubview(stickKnobView)

        // Нижние 6 слотов + кнопка '+' рядом со слотами
        let slotsBar = UIStackView()
        slotsBar.translatesAutoresizingMaskIntoConstraints = false
        slotsBar.axis = .horizontal
        slotsBar.spacing = 5
        slotsBar.distribution = .fillEqually
        view.addSubview(slotsBar)

        for idx in 0..<6 {
            let btn = UIButton(type: .system)
            btn.tag = idx
            btn.titleLabel?.numberOfLines = 2
            btn.titleLabel?.textAlignment = .center
            btn.titleLabel?.font = UIFont.systemFont(ofSize: 10, weight: .bold)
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
        view.addSubview(plusButton)

        NSLayoutConstraint.activate([
            fpsLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            fpsLabel.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 12),
            fpsLabel.widthAnchor.constraint(equalToConstant: 86),
            fpsLabel.heightAnchor.constraint(equalToConstant: 30),

            pauseButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            pauseButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -12),
            pauseButton.widthAnchor.constraint(equalToConstant: 82),
            pauseButton.heightAnchor.constraint(equalToConstant: 30),

            stickBaseView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 14),
            stickBaseView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -12),
            stickBaseView.widthAnchor.constraint(equalToConstant: 92),
            stickBaseView.heightAnchor.constraint(equalToConstant: 92),

            stickKnobView.centerXAnchor.constraint(equalTo: stickBaseView.centerXAnchor),
            stickKnobView.centerYAnchor.constraint(equalTo: stickBaseView.centerYAnchor),
            stickKnobView.widthAnchor.constraint(equalToConstant: 40),
            stickKnobView.heightAnchor.constraint(equalToConstant: 40),

            slotsBar.leadingAnchor.constraint(equalTo: stickBaseView.trailingAnchor, constant: 10),
            slotsBar.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -24),
            slotsBar.trailingAnchor.constraint(equalTo: plusButton.leadingAnchor, constant: -6),
            slotsBar.heightAnchor.constraint(equalToConstant: 46),

            plusButton.trailingAnchor.constraint(equalTo: actionButton.leadingAnchor, constant: -10),
            plusButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -24),
            plusButton.widthAnchor.constraint(equalToConstant: 42),
            plusButton.heightAnchor.constraint(equalToConstant: 46),

            actionButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -14),
            actionButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -18),
            actionButton.widthAnchor.constraint(equalToConstant: 60),
            actionButton.heightAnchor.constraint(equalToConstant: 60)
        ])

        refreshSlotButtons()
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
                btn.setTitle("\(i + 1)\n—", for: .normal)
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

    // MARK: - Gestures (Look & Stick)
    private func setupGestures() {
        let panLook = UIPanGestureRecognizer(target: self, action: #selector(handleLookPan(_:)))
        panLook.cancelsTouchesInView = false
        sceneView.addGestureRecognizer(panLook)

        let stickPan = UIPanGestureRecognizer(target: self, action: #selector(handleStickPan(_:)))
        stickBaseView.addGestureRecognizer(stickPan)
    }

    @objc private func handleLookPan(_ gesture: UIPanGestureRecognizer) {
        guard !isPausedGame else { return }
        let loc = gesture.location(in: view)
        if stickBaseView.frame.insetBy(dx: -16, dy: -16).contains(loc) {
            return
        }
        let delta = gesture.translation(in: view)
        yaw -= Float(delta.x) * 0.0055
        pitch = max(-Float.pi / 2.2, min(Float.pi / 2.2, pitch - Float(delta.y) * 0.0055))
        gesture.setTranslation(.zero, in: view)
    }

    @objc private func handleStickPan(_ gesture: UIPanGestureRecognizer) {
        guard !isPausedGame else { return }
        let maxRadius: CGFloat = 26
        let tr = gesture.translation(in: stickBaseView)
        let dist = hypot(tr.x, tr.y)
        let clampedX = dist > maxRadius ? tr.x / dist * maxRadius : tr.x
        let clampedY = dist > maxRadius ? tr.y / dist * maxRadius : tr.y

        switch gesture.state {
        case .changed:
            stickKnobView.transform = CGAffineTransform(translationX: clampedX, y: clampedY)
            moveInput = CGPoint(x: clampedX / maxRadius, y: clampedY / maxRadius)
        case .ended, .cancelled, .failed:
            UIView.animate(withDuration: 0.12) {
                self.stickKnobView.transform = .identity
            }
            moveInput = .zero
        default:
            break
        }
    }

    // MARK: - Spawn Menu ('+') & Pause Menu
    @objc private func openSpawnMenu() {
        guard spawnMenuOverlay == nil else { return }
        isPausedGame = true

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
        title.text = "Меню спавна (в выбранный слот \(selectedSlot + 1))"
        title.textColor = .white
        title.font = UIFont.boldSystemFont(ofSize: 16)
        card.addSubview(title)

        let closeBtn = UIButton(type: .system)
        closeBtn.translatesAutoresizingMaskIntoConstraints = false
        closeBtn.setTitle("✕", for: .normal)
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

        for item in SpawnItem.allCases {
            let b = UIButton(type: .system)
            b.setTitle("[\(item.badge)] \(item.rawValue)", for: .normal)
            b.setTitleColor(.white, for: .normal)
            b.titleLabel?.font = UIFont.systemFont(ofSize: 14, weight: .semibold)
            b.backgroundColor = UIColor.white.withAlphaComponent(0.12)
            b.layer.cornerRadius = 8
            b.heightAnchor.constraint(equalToConstant: 38).isActive = true
            b.addAction(UIAction { [weak self] _ in
                guard let self = self else { return }
                if item.isWeapon {
                    self.slots[self.selectedSlot] = item
                    self.refreshSlotButtons()
                    self.rebuildWeaponModel()
                } else {
                    let forward = self.cameraNode.presentation.worldFront
                    let spawnPos = SCNVector3(
                        self.playerPos.x + forward.x * 3.5,
                        max(0.8, self.playerPos.y + forward.y * 2.5),
                        self.playerPos.z + forward.z * 3.5
                    )
                    self.spawnEntity(item, at: spawnPos)
                }
                self.closeSpawnMenu()
            }, for: .touchUpInside)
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

    @objc private func closeSpawnMenu() {
        spawnMenuOverlay?.removeFromSuperview()
        spawnMenuOverlay = nil
        isPausedGame = false
    }

    @objc private func openPauseMenu() {
        guard pauseMenuOverlay == nil else { return }
        isPausedGame = true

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
        heading.text = "ПАУЗА"
        heading.textColor = .white
        heading.textAlignment = .center
        heading.font = UIFont.boldSystemFont(ofSize: 22)
        box.addArrangedSubview(heading)

        let resumeBtn = UIButton(type: .system)
        resumeBtn.setTitle("Продолжить", for: .normal)
        resumeBtn.setTitleColor(.white, for: .normal)
        resumeBtn.titleLabel?.font = UIFont.boldSystemFont(ofSize: 16)
        resumeBtn.backgroundColor = UIColor.systemGreen
        resumeBtn.layer.cornerRadius = 10
        resumeBtn.heightAnchor.constraint(equalToConstant: 44).isActive = true
        resumeBtn.addTarget(self, action: #selector(closePauseMenu), for: .touchUpInside)
        box.addArrangedSubview(resumeBtn)

        let exitBtn = UIButton(type: .system)
        exitBtn.setTitle("Выйти из игры", for: .normal)
        exitBtn.setTitleColor(.white, for: .normal)
        exitBtn.titleLabel?.font = UIFont.boldSystemFont(ofSize: 16)
        exitBtn.backgroundColor = UIColor.systemRed
        exitBtn.layer.cornerRadius = 10
        exitBtn.heightAnchor.constraint(equalToConstant: 44).isActive = true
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

    @objc private func exitGameApp() {
        UIApplication.shared.perform(#selector(NSXPCConnection.suspend))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            exit(0)
        }
    }
}
