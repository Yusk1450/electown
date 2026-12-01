//
//  ViewController.swift
//  electown
//
//  Created by ISHIGO Yusuke on 2026/12/01.
//

import UIKit
import CoreMotion

class ViewController: UIViewController
{
	let camera = CamCapture(isFront: false)
	var previewLayer:CALayer?

	let motionManager = CMMotionManager()
	var lastMagnitude:Double = 0.0
	let filteringFactor = 0.8
	
	var shotTimer:Timer?
	var willShot = false
	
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
				if (accele > 5.0)
				{
					self.willShot = true
					self.shotTimer?.invalidate()
					self.shotTimer = nil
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
	}
	
	@objc func shot()
	{
		self.shotTimer = nil
		self.willShot = false
		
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
                            "fileSearchStoreNames": ["fileSearchStores/electownlite-jsbxlweodrx9"],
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

}

