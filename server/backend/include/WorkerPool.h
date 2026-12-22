#pragma once

#include <condition_variable>
#include <functional>
#include <mutex>
#include <queue>
#include <thread>
#include <vector>

namespace libra::backend {

// 工作线程池：固定线程数 + 有界任务队列，队列满时拒绝新任务。
class WorkerPool {
  public:
    explicit WorkerPool(size_t size = 2) {
        for (size_t i = 0; i < size; ++i) {
            workers_.emplace_back([this] { run(); });
        }
    }

    ~WorkerPool() {
        {
            std::lock_guard<std::mutex> lock(mutex_);
            stopping_ = true;
        }

        ready_.notify_all();

        for (auto &t : workers_) {
            t.join();
        }
    }

    // 提交任务；停止中或队列已满（64 项）时返回 false。
    bool submit(std::function<void()> job) {
        {
            std::lock_guard<std::mutex> lock(mutex_);

            if (stopping_ || jobs_.size() >= 64) {
                return false;
            }

            jobs_.push(std::move(job));
        }

        ready_.notify_one();
        return true;
    }

  private:
    void run() {
        for (;;) {
            std::function<void()> job;

            {
                std::unique_lock<std::mutex> lock(mutex_);
                ready_.wait(lock, [this] { return stopping_ || !jobs_.empty(); });

                if (jobs_.empty()) {
                    return;
                }

                job = std::move(jobs_.front());
                jobs_.pop();
            }

            job();
        }
    }

    std::mutex mutex_;
    std::condition_variable ready_;
    std::queue<std::function<void()>> jobs_;
    std::vector<std::thread> workers_;
    bool stopping_ = false;
};

} // namespace libra::backend
