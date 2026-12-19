// session_id 格式：sq_<时间戳>_<随机>
export class SessionIdGenerator {
  private counter: number = 0;

  nextId(now: number): string {
    this.counter += 1;
    const rand = Math.floor(Math.random() * 0xFFFFFFFF).toString(36);
    return 'sq_' + now.toString() + '_' + rand + this.counter.toString(36);
  }
}
