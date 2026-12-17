// Downsample mono by integrating input samples over each 16 kHz interval.
// Keep the fractional phase between Web Audio render quanta, including 44.1 kHz.
class Mic extends AudioWorkletProcessor {
  constructor(){
    super()
    this.block=new Float32Array(640)
    this.index=0
    this.width=sampleRate/16000
    this.room=this.width
    this.sum=0
    this.port.onmessage=()=>{
      if(this.index) this.port.postMessage(this.block.slice(0,this.index))
      this.port.postMessage('end')
      this.stopped=true
    }
  }
  process(inputs){
    if(this.stopped) return false
    const channel=inputs[0][0]
    if(!channel) return true
    for(const value of channel){
      let left=1
      while(left>1e-8){
        const take=Math.min(this.room,left)
        this.sum+=take*value
        left-=take;this.room-=take
        if(this.room<1e-8){
          this.block[this.index++]=this.sum/this.width
          this.room=this.width;this.sum=0
          if(this.index===640){
            this.port.postMessage(this.block,[this.block.buffer])
            this.block=new Float32Array(640);this.index=0
          }
        }
      }
    }
    return true
  }
}
registerProcessor('habla-mic',Mic)
