//
//  ViewController.swift
//  electown
//
//  Created by ISHIGO Yusuke on 2026/12/01.
//

import UIKit
import CoreMotion
import SwiftyJSON
import AVFoundation

class ViewController: UIViewController, GeminiUtilDelegate, AVAudioPlayerDelegate
{
	let camera = CamCapture(isFront: false)
	var previewLayer:CALayer?

	let motionManager = CMMotionManager()
	var lastMagnitude:Double = 0.0
	let filteringFactor = 0.8
	
	var shotTimer:Timer?
	var willShot = false
    
    var sound = "";
    var audioPlayer: AVAudioPlayer!
    
    var soundIndex = -1;
	
    @IBOutlet weak var bg: UIImageView!
    
    @IBOutlet weak var sleep_btn: UIButton!
    var isSleeping = false
    
    
    override func viewDidLoad()
	{
		super.viewDidLoad()
		
		if (self.motionManager.isAccelerometerAvailable)
		{
			// 加速度センサ取得間隔（1Hz）
			self.motionManager.accelerometerUpdateInterval = 0.25
			
			self.motionManager.startAccelerometerUpdates(to: .main,
														 withHandler: { [weak self] (data, err) in
				guard let self = self else { return }
				
				guard let data = data?.acceleration else
				{
					return
				}
				
				let accele = self.procAccele(acceleData: data)

				print(accele)
				if (accele > 10.0)
				{
					self.willShot = true
					self.shotTimer?.invalidate()
					self.shotTimer = nil
                    self.bg.image = UIImage(named: "bg_black")
				}
				else {
					if (self.shotTimer == nil && self.willShot)
					{
						self.shotTimer = Timer.scheduledTimer(timeInterval: 5.0,
															  target: self,
															  selector: #selector(self.shot),
															  userInfo: nil,
															  repeats: false)
					}
				}
			})
		}
		
		self.setupCamera(cameraSize: self.view.frame.size)
		self.camera.zoomFactor = 2.3
        
        GeminiUtil.shared.delegate = self
        self.view.bringSubviewToFront(self.bg)
        self.view.bringSubviewToFront(self.sleep_btn)

        
	}
	
    @IBAction func isSleep(_ sender: Any) {
        if (self.isSleeping == false)
        {
            self.audioPlayer.setVolume(0.0, fadeDuration: 1.0)
            self.audioPlayer?.stop()
            self.isSleeping = true
            self.sleep_btn.setImage(UIImage(named: "sleep"), for: .normal)
        }
        else if(self.isSleeping == true)
        {
            
            self.isSleeping = false
            self.sleep_btn.setImage(UIImage(named: "no_sleep"), for: .normal)
        }
    }
    
    @objc func shot()
	{
        if(isSleeping == true)
        {
            return
        }
        
        self.bg.image = UIImage(named: "bg_green")
		self.shotTimer = nil
		self.willShot = false
        self.audioPlayer.setVolume(0.0, fadeDuration: 1.0)
        self.audioPlayer?.stop()
        self.shotTimer?.invalidate()
		
		self.camera.capture(captureCompProc: { (img) in
			
			guard let resized = img.resize(ratio: 0.5)?.jpegData(compressionQuality: 0.6)?.base64EncodedString() else {
				return
			}
			
			let parameters: [String: Any] = [
				"contents": [
					[
						"role": "user",
						"parts": [
							["text": """
                                登録画像のうち、入力画像に似ているもののdisplay_nameを、
                                似ている順上位1つだけをJSON配列だけで返してください。
                                検索は1回だけ。返ってきた画像だけで直ちにJSONを返す。追加の検索はしない。
                                重複は除く。説明は不要。無ければ[]。コード欄で囲まない。
                                """],
							["inlineData": [
								"mimeType": "image/jpeg",
								"data": resized
							]]
						]
					]
				],
                "tools": [
                    [
                        "fileSearch":[
                            "fileSearchStoreNames": ["fileSearchStores/electownlite-rlpi88pzzkd5"],
                            "topK": 8
                        ]
                    ]
                ],
                "generationConfig": [
                    "thinkingConfig": [
                        "thinkingLevel": "LOW"
                    ]
                ]
			]
			
			GeminiUtil.shared.requestGemini(params: parameters)
			
		})
	}
    
    func didReceiveGeneratedJson(_ json: JSON)
    {
        let candidate = json["candidates"][0]
            let content = candidate["content"]
            let part = content["parts"][0]
            let text = part["text"].stringValue

        print(text)
        
        if (willShot == true)
        {
            return
        }
        
        let result = JSON(parseJSON: text)
        self.sound = result[0].stringValue
        if (self.sound.isEmpty)
        {
            self.sound = "buzzer"
        }
        
        self.changeSond()
        
        guard let path = Bundle.main.path(forResource: self.sound + String(self.soundIndex), ofType: "mp3")
            else{
                return
            }
        
        
        if let player = self.audioPlayer
        {
            player.setVolume(0.0, fadeDuration: 1.0)

            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0)
            {
                player.stop()
            }
        }
        
        self.audioPlayer = try? AVAudioPlayer(contentsOf: URL(fileURLWithPath: path))
        self.audioPlayer.delegate = self
        self.audioPlayer.prepareToPlay()
        
        self.audioPlayer.volume = 0.0
        if (self.sound == "buzzer")
        {
            return
        }
        self.audioPlayer.play()
        self.audioPlayer.setVolume(1.0, fadeDuration: 1.0)
    }
	
	func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool)
	{
        self.changeSond()
	}
	
	private func setupCamera(cameraSize:CGSize)
	{
		self.previewLayer = self.camera.previewLayerWithFrame(
			CGRect(x: self.view.frame.size.width/2.0 - cameraSize.width/2.0,
				   y: self.view.frame.size.height/2.0 - cameraSize.height/2.0,
				   width: cameraSize.width,
				   height: cameraSize.height))
		
		if let previewLayer = self.previewLayer
		{
			self.view.layer.addSublayer(previewLayer)
		}
	}

	func procAccele(acceleData:CMAcceleration) -> Double
	{
		let mag = sqrt(acceleData.x * acceleData.x
							 + acceleData.y * acceleData.y
							 + acceleData.z * acceleData.z)
		
		self.lastMagnitude = mag * filteringFactor + (self.lastMagnitude * (1.0 - filteringFactor))
		return abs(mag - self.lastMagnitude) * 1000.0
	}
    
    func changeSond()
    {
        if (self.sound == "city")
        {
            soundIndex = Int.random(in: 0...5)
        }
        else if (self.sound == "dam")
        {
            soundIndex = Int.random(in: 0...3)
        }
        else if (self.sound == "forest")
        {
            soundIndex = Int.random(in: 0...4)
        }
        else if (self.sound == "industrialLeft")
        {
            soundIndex = Int.random(in: 0...4)
        }
        else if (self.sound == "industrialRight")
        {
            soundIndex = Int.random(in: 0...4)
        }
        else if (self.sound == "port")
        {
            soundIndex = Int.random(in: 0...6)
        }
        else if (self.sound == "river")
        {
            soundIndex = Int.random(in: 0...3)
        }
        else if (self.sound == "townLeft")
        {
            soundIndex = Int.random(in: 0...5)
        }
        else if (self.sound == "townRight")
        {
            soundIndex = Int.random(in: 0...5)
        }
    }

}

