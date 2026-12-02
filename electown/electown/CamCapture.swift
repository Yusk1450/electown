//
//  CamCapture.swift
//  CameraSample
//
//  Created by Yusk1450 on 2018/01/19.
//  Copyright © 2018年 Yusk. All rights reserved.
//

import UIKit
import AVFoundation
import CoreVideo

class CamCapture: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate
{
	private var captureSession:AVCaptureSession?
	private var captureDevice:AVCaptureDevice?
	private var dataOutput:AVCaptureVideoDataOutput?
	private var videoConnection:AVCaptureConnection?
	private(set) var isCapturing = false
	private var isFront = false
	
	private var captureCompProc:((_ img:UIImage) -> Void)?
	
	private let sampleBufferQueue = DispatchQueue(label: "CamCapture.sampleBuffer")
	private let ciContext = CIContext()
	
	var zoomFactor:CGFloat
	{
		get
		{
			return self.captureDevice?.videoZoomFactor ?? self.requestedZoomFactor
		}
		set
		{
			self.requestedZoomFactor = newValue

			guard let captureDevice = self.captureDevice else
			{
				return
			}
			
			let factor = min(max(self.requestedZoomFactor, captureDevice.minAvailableVideoZoomFactor),
							 captureDevice.maxAvailableVideoZoomFactor)
			
			try? captureDevice.lockForConfiguration()
			captureDevice.videoZoomFactor = factor
			captureDevice.unlockForConfiguration()
		}
	}
	
	// カメラを切り替えても倍率を維持するために保持する
	private var requestedZoomFactor:CGFloat = 1.0
	
	init(isFront:Bool = false)
	{
		super.init()
		
		self.setupAVCapture(isFront: isFront)
	}
	
	deinit
	{
		self.disposeAVCapture()
	}
	
	/* -----------------------------------------------------
	* 初期化処理
	------------------------------------------------------ */
	func setupAVCapture(isFront:Bool)
	{
		self.disposeAVCapture()
		
		self.isFront = isFront
		
		self.captureSession = AVCaptureSession()
		
		if let captureSession = self.captureSession
		{
			captureSession.sessionPreset = AVCaptureSession.Preset.photo
			
			guard let input = self.captureDeviceInput() else
			{
				print("Failed: Get capture device input.")
				return
			}
			
			if (captureSession.canAddInput(input))
			{
				captureSession.addInput(input)
			}
			
			self.dataOutput = captureDataOutput()
			guard let dataOutput = self.dataOutput else
			{
				print("Failed: Get capture device output.")
				return
			}
			
			if (captureSession.canAddOutput(dataOutput))
			{
				captureSession.addOutput(dataOutput)
			}
			
			// 露出固定
			//		var err:NSErrorPointer = nil
			//		let captureDevice:AVCaptureDevice = AVCaptureDevice.defaultDeviceWithMediaType(AVMediaTypeVideo)
			//		captureDevice.lockForConfiguration(err)
			//		captureDevice.exposureMode = AVCaptureExposureMode.Locked
			//		captureDevice.unlockForConfiguration()
			
			self.videoConnection = dataOutput.connection(with: AVMediaType.video)
			self.videoConnection?.videoOrientation = AVCaptureVideoOrientation.landscapeRight
			
			captureSession.startRunning()
		}
	}
	
	/* -----------------------------------------------------
	* 終了処理
	------------------------------------------------------ */
	func disposeAVCapture()
	{
		guard let captureSession = self.captureSession else
		{
			return
		}
		
		captureSession.stopRunning()
		
		for output in captureSession.outputs
		{
			captureSession.removeOutput(output)
		}
		
		for input in captureSession.inputs
		{
			captureSession.removeInput(input)
		}
		
		self.dataOutput?.setSampleBufferDelegate(nil, queue: nil)
		self.dataOutput = nil
		self.captureDevice = nil
	}
	
	/* -----------------------------------------------------
	* プレビューレイヤーを返す
	------------------------------------------------------ */
	func previewLayerWithFrame(_ frame:CGRect) -> AVCaptureVideoPreviewLayer?
	{
		guard let captureSession = self.captureSession else
		{
			return nil
		}
		
		let videoPreviewLayer = AVCaptureVideoPreviewLayer(session: captureSession)
		videoPreviewLayer.connection?.videoOrientation = AVCaptureVideoOrientation.landscapeRight
		
		// 指定したframeと実際のカメラ画像のサイズ（captureSession.sessionPresetに指定）を比較して、
		// 差が少ない辺に合わせ、アスペクト比を変更しないで、はみ出した部分は隠す
		videoPreviewLayer.videoGravity = AVLayerVideoGravity.resizeAspectFill
		videoPreviewLayer.frame = frame
		
		// フロントカメラの場合は反転する
		if (self.isFront)
		{
			videoPreviewLayer.setAffineTransform(CGAffineTransform(scaleX: -1.0, y: 1.0))
		}
		
		return videoPreviewLayer
	}
	
	/* -----------------------------------------------------
	* キャプチャする
	------------------------------------------------------ */
	func capture(captureCompProc:@escaping (_ img:UIImage) -> Void)
	{
		if (self.isCapturing)
		{
			return
		}
		
		self.isCapturing = true
		
		self.captureCompProc = captureCompProc
	}
	
	func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection)
	{
		if (!self.isCapturing)
		{
			return
		}
		
		guard let img = self.imageFromSampleBuffer(sampleBuffer) else
		{
			self.isCapturing = false
			return
		}
		
		// フレームを採用した時点で解除する（次のフレームが入り込むのを防ぐ）
		self.isCapturing = false
		
		DispatchQueue.main.async
		{
			self.captureCompProc?(img)
			self.captureCompProc = nil
		}
	}
	
	private func imageFromSampleBuffer(_ sampleBuffer:CMSampleBuffer) -> UIImage?
	{
		guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else
		{
			print("Failed: Get image buffer.")
			return nil
		}
		
		let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
		
		guard let cgImage = self.ciContext.createCGImage(ciImage, from: ciImage.extent) else
		{
			print("Failed: Create image from image buffer.")
			return nil
		}
		
		return UIImage(cgImage: cgImage)
	}
	
	private func captureDeviceInput() -> AVCaptureDeviceInput?
	{
		var position = AVCaptureDevice.Position.back
		if (self.isFront)
		{
			position = AVCaptureDevice.Position.front
		}
		
		guard let captureDevice = AVCaptureDevice.default(AVCaptureDevice.DeviceType.builtInWideAngleCamera,
														  for: AVMediaType.video,
														  position: position) else
		{
			print("ERROR: Missing camera.")
			return nil
		}
		
		self.captureDevice = captureDevice
		
		let deviceInput = try? AVCaptureDeviceInput(device: captureDevice)
		return deviceInput
	}
	
	fileprivate func captureDataOutput() -> AVCaptureVideoDataOutput
	{
		let dataOutput = AVCaptureVideoDataOutput()
		dataOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
		dataOutput.alwaysDiscardsLateVideoFrames = true
		dataOutput.setSampleBufferDelegate(self, queue: self.sampleBufferQueue)
		
		for connection in dataOutput.connections
		{
			if (connection.isVideoOrientationSupported)
			{
				connection.videoOrientation = AVCaptureVideoOrientation.landscapeRight
			}
		}
		
		return dataOutput
	}
}

